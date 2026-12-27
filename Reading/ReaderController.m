#import "ReaderBridge.h"
@import WebKit;
@import PDFKit;
@import QuickLook;
@import AVFoundation;
// Everything that comes from the page is untrusted JSON. Check the type before using a value.
static NSString *AsString(id v) { return [v isKindOfClass:[NSString class]] ? v : nil; }
static NSNumber *AsNumber(id v) { return [v isKindOfClass:[NSNumber class]] ? v : nil; }
static NSDictionary *AsDict(id v) { return [v isKindOfClass:[NSDictionary class]] ? v : nil; }

static NSString *Folder(void) {
#if DEBUG
    if ([NSProcessInfo.processInfo.environment[@"SHUATI_DEMO"] isEqualToString:@"pdfTiming"]) {
        return [NSTemporaryDirectory() stringByAppendingPathComponent:@"PDFTimingTest"];
    }
#endif
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Yandu"];
}
static NSString *Path(id value) {
    NSString *file=AsString(value);
    if (!file.length || ![file isEqualToString:file.lastPathComponent] ||
        ![file hasPrefix:@"document-"] || [file containsString:@".."]) return nil;
    return [Folder() stringByAppendingPathComponent:file];
}
static NSData *UTF(id s) { return [AsString(s) dataUsingEncoding:NSUTF8StringEncoding]; }
static NSString *Text(NSData *d) { return d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : nil; }
#include "Paper.h"
#include "Inbox.h"
#include "Transfer.h"

// Read a private copy, never the provider's mutable file. Only metadata crosses to JS.
static NSDictionary *StagePDF(NSURL *src) {
    if(!src.path.length)return @{@"error":@"无法读取所选文件"};
    NSFileManager *fm=[NSFileManager defaultManager];
    NSDictionary *attrs=[fm attributesOfItemAtPath:src.path error:nil];
    unsigned long long size=[AsNumber(attrs[NSFileSize]) unsignedLongLongValue];
    if(![AsString(attrs[NSFileType]) isEqualToString:NSFileTypeRegular] || !size || size>160000000)
        return @{@"error":@"请选择已下载、非空且不超过 160 MB 的 PDF"};
    NSString *name=[NSString stringWithFormat:@"document-%@.pdf",[NSUUID UUID].UUIDString];
    NSString *dest=Path(name);
    if(!dest || ![fm copyItemAtPath:src.path toPath:dest error:nil])
        return @{@"error":@"复制 PDF 失败，请确认文件已下载且有足够空间"};
    PDFDocument *doc=[[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:dest]];
    if(!doc || doc.isLocked || !doc.pageCount || doc.pageCount>3000){
        [fm removeItemAtPath:dest error:nil];
        return @{@"error":doc.pageCount>3000?@"PDF 超过 3000 页，请拆分后导入":@"PDF 已加密或无法读取"};
    }
    return @{@"name":src.lastPathComponent?:name,@"file":name,@"pageCount":@(doc.pageCount)};
}

// "Open in" leaves a copy in Documents/Inbox that the app owns. The library keeps its own copy.
static void RemoveOpenInCopy(NSURL *url) {
    if(!url.isFileURL || !url.path.length)return;
    NSString *inbox=[[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/Inbox"] stringByResolvingSymlinksInPath];
    NSString *parent=[[url.path stringByResolvingSymlinksInPath] stringByDeletingLastPathComponent];
    if([parent isEqualToString:inbox])[[NSFileManager defaultManager] removeItemAtPath:url.path error:nil];
}

#include "Music.h"

// WKUserContentController retains the handler. Keep the controller out of that cycle.
@interface YDMessageRelay : NSObject <WKScriptMessageHandler>
@property(nonatomic,weak) id<WKScriptMessageHandler> receiver;
@end
@implementation YDMessageRelay
- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message {
    [self.receiver userContentController:controller didReceiveScriptMessage:message];
}
@end

@interface YDReaderController () <WKScriptMessageHandler, WKNavigationDelegate, UIDocumentPickerDelegate, QLPreviewControllerDataSource, QLPreviewControllerDelegate, AVSpeechSynthesizerDelegate>
@property(nonatomic,assign) NSInteger transferChange;
@property(nonatomic,strong) YDWeb *browser;
@property(nonatomic,strong) YDPaper *paper;
@property(nonatomic,strong) NSMutableArray *incoming;
@property(nonatomic,copy) NSString *lastImport;
@property(nonatomic,assign) double lastImportTime;
@property(nonatomic,strong) YDMusic *music;
// Isolated from the PDFView and curl renderers, accessed on the serial IO queue.
@property(nonatomic,strong) PDFDocument *studyDoc;
@property(nonatomic,copy) NSString *studyPath;
@property(nonatomic,strong) NSNumber *pickerID;
@property(nonatomic,strong) NSURL *previewURL;
@property(nonatomic,assign) BOOL readingPDF;
@property(nonatomic,strong) AVSpeechSynthesizer *voice;
@property(nonatomic,strong) NSOperationQueue *io,*drawing;
@property(nonatomic,strong) PDFDocument *pageDoc; // used on the drawing queue only
@property(nonatomic,copy) NSString *pagePath;
@property(nonatomic,assign) BOOL night;
@end

@implementation YDReaderController
- (void)viewDidLoad {
    [super viewDidLoad];
    [[NSFileManager defaultManager] createDirectoryAtPath:Folder() withIntermediateDirectories:YES attributes:nil error:nil];
    self.io=[NSOperationQueue new];self.io.maxConcurrentOperationCount=1;
    self.drawing=[NSOperationQueue new];self.drawing.maxConcurrentOperationCount=1;
    self.voice=[AVSpeechSynthesizer new];self.voice.delegate=self;
    WKWebViewConfiguration *config=[WKWebViewConfiguration new];
    YDMessageRelay *relay=[YDMessageRelay new];
    relay.receiver=self;
    [config.userContentController addScriptMessageHandler:relay name:@"reader"];
    self.incoming=[NSMutableArray array];
    // PDFKit and the page must have the same origin, including with the host tab bar present.
    UIView *surface=[[UIView alloc] initWithFrame:self.view.bounds];
    surface.clipsToBounds=YES;
    surface.translatesAutoresizingMaskIntoConstraints=NO;
    [self.view addSubview:surface];
    UILayoutGuide *guide=self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [surface.topAnchor constraintEqualToAnchor:guide.topAnchor],
        [surface.bottomAnchor constraintEqualToAnchor:guide.bottomAnchor],
        [surface.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor],
        [surface.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor]
    ]];
    self.browser=[[YDWeb alloc] initWithFrame:surface.bounds configuration:config];
    self.browser.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    self.browser.navigationDelegate=self;
    self.browser.scrollView.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentNever;
    self.browser.scrollView.bounces=NO;
    self.view.backgroundColor=UIColor.systemGroupedBackgroundColor;
    self.browser.opaque=NO;self.browser.backgroundColor=[UIColor clearColor];
    self.browser.contentScaleFactor=[UIScreen mainScreen].scale;
    self.browser.scrollView.backgroundColor=[UIColor clearColor];
    [surface addSubview:self.browser];
    self.paper=[YDPaper new];self.paper.web=self.browser;self.paper.host=surface;
    NSURL *file=[[NSBundle mainBundle] URLForResource:@"index" withExtension:@"html" subdirectory:@"YanduWeb"];
    if(file)[self.browser loadFileURL:file allowingReadAccessToURL:file.URLByDeletingLastPathComponent];
}
- (UIStatusBarStyle)preferredStatusBarStyle { return self.night? UIStatusBarStyleLightContent:UIStatusBarStyleDarkContent; }
- (void)setReaderVisible:(BOOL)visible {
    [self.browser evaluateJavaScript:visible ? @"window.ydVisibility && window.ydVisibility(true)" :
        @"window.ydVisibility && window.ydVisibility(false)" completionHandler:nil];
}
- (void)becameActive {
    if(self.browser)[self.browser evaluateJavaScript:@"window.ydIncoming && window.ydIncoming()" completionHandler:nil];
}
// PDFKit remains loaded in two-page mode. Its hidden flag is not an exit.
// Count only an open, unblocked document or its native PDF preview, never extraction/indexing.
- (void)syncPDFReading {
    BOOL reading = self.previewURL ? [self.previewURL.pathExtension.lowercaseString isEqualToString:@"pdf"]
                                  : (self.paper.pdf.document != nil && !self.paper.blocked);
    if (reading == self.readingPDF) return;
    self.readingPDF = reading;
    if (self.pdfReadingChanged) self.pdfReadingChanged(reading);
}
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView {
    [self.paper close];
    [self syncPDFReading];
    [webView reload];
}
- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)action decisionHandler:(void (^)(WKNavigationActionPolicy))decide {
    NSURL *u=action.request.URL;
    decide(u.isFileURL && [u.path isEqualToString:[[NSBundle mainBundle] pathForResource:@"index" ofType:@"html" inDirectory:@"YanduWeb"]] ? WKNavigationActionPolicyAllow:WKNavigationActionPolicyCancel);
}
- (void)reply:(NSNumber *)i data:(id)result error:(NSString *)error {
    if(!i)return;
    NSDictionary *packet=@{@"id":i,@"data":result?:@"",@"error":error?:@""};
    if(![NSJSONSerialization isValidJSONObject:packet]){
        packet=@{@"id":i,@"data":@"",@"error":@"原生层返回的数据无法编码"};
        if(![NSJSONSerialization isValidJSONObject:packet])return; // e.g. a NaN id
    }
    NSString *json=Text([NSJSONSerialization dataWithJSONObject:packet options:0 error:nil]);
    if(!json)return;
    NSString *script=[NSString stringWithFormat:@"window.receiveNative && window.receiveNative(%@);",json];
    [[NSOperationQueue mainQueue] addOperationWithBlock:^{[self.browser evaluateJavaScript:script completionHandler:nil];}];
}
// Presenting over a sheet that is still on screen is refused by UIKit; tell the page instead.
- (BOOL)busy:(NSNumber *)i {
    if(!self.presentedViewController)return NO;
    [self reply:i data:nil error:@"请先关闭当前窗口"];return YES;
}
- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)msg {
    if(!msg.frameInfo.isMainFrame||msg.webView!=self.browser||!self.browser.URL.isFileURL)return;
    NSDictionary *body=AsDict(msg.body);
    NSNumber *i=AsNumber(body[@"id"]);NSString *action=AsString(body[@"action"]);
    NSDictionary *p=AsDict(body[@"payload"])?:[NSDictionary dictionary];
    if(!action){[self reply:i data:nil error:@"未知操作"];return;}
    if([action isEqualToString:@"music"]){
        if(!self.music)self.music=[YDMusic new];
        [self.music handle:p host:self reply:^(id result,NSString *error){[self reply:i data:result error:error];}];
        return;
    }
    if([action isEqualToString:@"studyText"]){
        NSString *path=Path(p[@"file"]);
        NSUInteger page=AsNumber(p[@"page"]).unsignedIntegerValue;
        NSUInteger offset=AsNumber(p[@"offset"]).unsignedIntegerValue;
        [self.io addOperationWithBlock:^{@autoreleasepool{
            if(!path){self.studyDoc=nil;self.studyPath=nil;[self reply:i data:nil error:nil];return;}
            if(![path isEqual:self.studyPath]||!self.studyDoc){
                self.studyDoc=[[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:path]];
                self.studyPath=path;
            }
            if(page>=self.studyDoc.pageCount){[self reply:i data:nil error:@"PDF 页读取失败"];return;}
            PDFPage *leaf=[self.studyDoc pageAtIndex:page];
            NSString *raw=leaf.string;
            if(offset>=raw.length){[self reply:i data:@{} error:nil];return;}
            NSUInteger length=MIN((NSUInteger)12000,raw.length-offset);
            if(offset+length<raw.length){
                unichar last=[raw characterAtIndex:offset+length-1];
                if(last>=0xd800&&last<=0xdbff)length--;
            }
            [self reply:i data:@{@"part":YDText(leaf,raw,offset,length),@"next":@(offset+length<raw.length?offset+length:0)} error:nil];
        }}];return;
    }
    if([action isEqualToString:@"studyIndex"]){
        NSString *key=AsString(p[@"key"]),*op=AsString(p[@"op"]),*data=AsString(p[@"text"]);
        if(!key.length||[key rangeOfString:@"^[A-Za-z0-9_-]{1,80}$" options:NSRegularExpressionSearch].location==NSNotFound){
            [self reply:i data:nil error:@"书籍编号无效"];return;
        }
        [self.io addOperationWithBlock:^{@autoreleasepool{
            NSString *path=[Folder() stringByAppendingPathComponent:[@"index-" stringByAppendingString:key]];
            if([op isEqual:@"save"]){
                BOOL ok=data.length&&data.length<=24000000&&[UTF(data) writeToFile:path options:NSDataWritingAtomic|NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication error:nil];
                [self reply:i data:nil error:ok?nil:@"无法保存索引，请检查可用空间或缩小书籍"];
            }else if([op isEqual:@"remove"]){
                BOOL ok=![NSFileManager.defaultManager fileExistsAtPath:path]||[NSFileManager.defaultManager removeItemAtPath:path error:nil];
                [self reply:i data:nil error:ok?nil:@"索引删除失败"];
            }else [self reply:i data:Text([NSData dataWithContentsOfFile:path]) error:nil];
        }}];return;
    }
    if([action isEqualToString:@"jacket"]){
        NSString *key=AsString(p[@"key"]),*op=AsString(p[@"op"]);
        if(!key.length||[key rangeOfString:@"^[a-z0-9]{5,32}$" options:NSRegularExpressionSearch].location==NSNotFound){
            [self reply:i data:nil error:@"封面编号无效"];return;
        }
        [self.io addOperationWithBlock:^{
            NSString *file=[Folder() stringByAppendingPathComponent:[@"jacket-" stringByAppendingString:key]];
            if([op isEqual:@"write"]){
                NSString *data=AsString(p[@"data"]);
                BOOL ok=data.length<6000000&&[data hasPrefix:@"data:image/"]&&[UTF(data) writeToFile:file atomically:YES];
                [self reply:i data:nil error:ok?nil:@"封面保存失败"];
            }else if([op isEqual:@"delete"]){
                [NSFileManager.defaultManager removeItemAtPath:file error:nil];[self reply:i data:nil error:nil];
            }else [self reply:i data:Text([NSData dataWithContentsOfFile:file]) error:nil];
        }];return;
    }
    if([action isEqualToString:@"paper"]){
        id result=[self.paper command:p path:Path(p[@"file"])];
        [self syncPDFReading];
        [self reply:i data:result error:nil];return;
    }
    if([action isEqualToString:@"pageImage"]){
        NSString *path=Path(p[@"file"]);
        NSUInteger page=[AsNumber(p[@"page"]) unsignedIntegerValue];
        double width=[AsNumber(p[@"width"]) doubleValue];
        [self.drawing addOperationWithBlock:^{@autoreleasepool{
            if(!path){self.pageDoc=nil;self.pagePath=nil;[self reply:i data:nil error:nil];return;}
            if(![path isEqualToString:self.pagePath]){
                self.pageDoc=[[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:path]];self.pagePath=path;
            }
            NSDictionary *image=self.pageDoc?YDPageImage(self.pageDoc,page,width):nil;
            [self reply:i data:image error:image?nil:@"无法绘制此页"];
        }}];return;
    }
    if([action isEqualToString:@"inkLoad"] || [action isEqualToString:@"inkSave"]){
        NSString *base=Path(p[@"file"]);NSString *text=AsString(p[@"text"]);
        BOOL load=[action isEqualToString:@"inkLoad"];
        [self.io addOperationWithBlock:^{
            if(!base){[self reply:i data:nil error:@"文档副本不存在"];return;}
            NSString *file=[base stringByAppendingString:@".ink"];
            BOOL exists=[[NSFileManager defaultManager] fileExistsAtPath:file];
            if(load){
                NSString *saved=Text([NSData dataWithContentsOfFile:file]);
                [self reply:i data:saved error:(exists&&!saved)?@"手写笔记读取失败":nil];return;
            }
            BOOL done=text.length?[UTF(text) writeToFile:file options:NSDataWritingAtomic|NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication error:nil]
                :(!exists||[[NSFileManager defaultManager] removeItemAtPath:file error:nil]);
            [self reply:i data:nil error:done?nil:@"手写笔记保存失败，请检查剩余空间"];
        }];return;
    }
    if([action isEqualToString:@"copyCode"]){
        NSString *code=AsString(p[@"text"]);
        if(code.length && code.length<=500000)[UIPasteboard generalPasteboard].string=code;
        [self reply:i data:nil error:code.length&&code.length<=500000?nil:@"代码为空或过长"];return;
    }
    if([action isEqualToString:@"transferStatus"]){
        [self reply:i data:@{@"ready":@(YDHasTransfer()),@"change":@([UIPasteboard generalPasteboard].changeCount)} error:nil];return;
    }
    if([action isEqualToString:@"transferAck"]){
        UIPasteboard *board=[UIPasteboard generalPasteboard];
        if(self.transferChange && board.changeCount==self.transferChange && YDHasTransfer())board.items=[NSMutableArray array];
        self.transferChange=0;[self reply:i data:nil error:nil];return;
    }
    if([action isEqualToString:@"transferPDF"]){
        UIPasteboard *board=[UIPasteboard generalPasteboard];
        NSInteger change=board.changeCount;
        NSDictionary *item=YDHasTransfer()?AsDict(board.items.firstObject):nil;
        NSData *bytes=item[YDPDFType],*meta=item[YDTitleType];
        if(![bytes isKindOfClass:[NSData class]]||!bytes.length||bytes.length>YDTransferLimit||
           ![meta isKindOfClass:[NSData class]]||meta.length>4096||board.changeCount!=change){
            [self reply:i data:nil error:@"未读到研读 PDF。请允许粘贴，或重新分享后在 5 分钟内导入。"];return;
        }
        self.transferChange=change;
        [self.io addOperationWithBlock:^{@autoreleasepool{
            NSString *file=[NSString stringWithFormat:@"document-%@.pdf",[NSUUID UUID].UUIDString];
            NSString *path=Path(file),*title=Text(meta).lastPathComponent;
            if(![title.pathExtension.lowercaseString isEqualToString:@"pdf"])title=@"微信文档.pdf";
            if(![bytes writeToFile:path options:NSDataWritingAtomic|NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication error:nil]){
                [self reply:i data:nil error:@"保存失败，请检查剩余空间"];return;
            }
            PDFDocument *doc=SharedDocument(path);
            if(!doc){[[NSFileManager defaultManager] removeItemAtPath:path error:nil];[self reply:i data:nil error:@"PDF 无法读取、已加密或超过 3000 页"];return;}
            [self reply:i data:@{@"name":title,@"file":file,@"pageCount":@(doc.pageCount)} error:nil];
        }}];return;
    }
    if([action isEqualToString:@"inboxStatus"]){
        [self reply:i data:@{@"available":@(SharedFolder()!=nil)} error:nil];return;
    }
    if([action isEqualToString:@"inbox"] || [action isEqualToString:@"ackInbox"] || [action isEqualToString:@"discardInbox"]){
        NSString *shareID=AsString(p[@"shareID"]);
        [self.io addOperationWithBlock:^{
            if([action isEqualToString:@"inbox"])[self reply:i data:Inbox() error:nil];
            else {
                if(shareID.length){
                    if([action isEqualToString:@"ackInbox"])AckInbox(shareID);else DiscardInbox(shareID);
                }
                [self reply:i data:nil error:nil];
            }
        }];return;
    }
    if([action isEqualToString:@"source"]){
        NSString *address=AsString(p[@"url"]);
        NSURL *u=address.length?[NSURL URLWithString:address]:nil;
        if([u.scheme.lowercaseString isEqualToString:@"https"]&&u.host.length)
            [[UIApplication sharedApplication] openURL:u options:[NSDictionary dictionary] completionHandler:nil];
        [self reply:i data:nil error:nil];return;
    }
    if([action isEqualToString:@"incoming"]){
        NSDictionary *item=self.incoming.firstObject;
        if(item)[self.incoming removeObjectAtIndex:0];
        [self reply:i data:item?:[NSDictionary dictionary] error:nil];return;
    }
    NSString *library=[Folder() stringByAppendingPathComponent:@"reading.json"];
    if([action isEqualToString:@"load"]){
        [self.io addOperationWithBlock:^{
            BOOL exists=[[NSFileManager defaultManager] fileExistsAtPath:library];
            NSString *data=Text([NSData dataWithContentsOfFile:library]);
            [self reply:i data:data error:(exists&&!data)?@"读取失败":nil];
        }];return;
    }
    if([action isEqualToString:@"store"]){
        NSData *bytes=UTF(p[@"text"]);
        [self.io addOperationWithBlock:^{
            BOOL done=[bytes writeToFile:library options:NSDataWritingAtomic|NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication error:nil];
            [self reply:i data:nil error:done?nil:@"书库写入失败"];
        }];return;
    }
    if([action isEqualToString:@"theme"]){
        self.night=[AsNumber(p[@"dark"]) boolValue];[self setNeedsStatusBarAppearanceUpdate];
    }else if([action isEqualToString:@"pick"]){
        if(self.pickerID){[self reply:i data:nil error:@"请先完成当前导入"];return;}
        if([self busy:i])return;
        self.pickerID=i;
        UIDocumentPickerViewController *picker=[[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.data"] inMode:UIDocumentPickerModeImport];
        picker.delegate=self;
        [self presentViewController:picker animated:YES completion:nil];return;
    }else if([action isEqualToString:@"preview"]){
        NSString *file=Path(p[@"file"]);
        if(!file||![[NSFileManager defaultManager] fileExistsAtPath:file]){[self reply:i data:nil error:@"本地副本不存在"];return;}
        if([self busy:i])return;
        NSURL *url=[NSURL fileURLWithPath:file];
        if(![QLPreviewController canPreviewItem:url]){[self reply:i data:nil error:@"系统不支持此文件的原版预览"];return;}
        QLPreviewController *q=[QLPreviewController new];
        self.previewURL=url;
        q.dataSource=self;
        q.delegate=self;
        [self presentViewController:q animated:YES completion:^{ [self syncPDFReading]; }];
    }else if([action isEqualToString:@"remove"]){
        NSString *file=Path(p[@"file"]);
        if(file){
            [[NSFileManager defaultManager] removeItemAtPath:file error:nil];
            [[NSFileManager defaultManager] removeItemAtPath:[file stringByAppendingString:@".ink"] error:nil];
        }
    }else if([action isEqualToString:@"share"]){
        if([self busy:i])return;
        NSString *file=[NSTemporaryDirectory() stringByAppendingPathComponent:@"研读笔记.md"];
        if(![UTF(p[@"text"]) writeToFile:file atomically:YES]){[self reply:i data:nil error:@"导出失败"];return;}
        UIActivityViewController *vc=[[UIActivityViewController alloc] initWithActivityItems:@[[NSURL fileURLWithPath:file]] applicationActivities:nil];
        vc.popoverPresentationController.sourceView=self.view;
        CGRect frame=self.view.bounds;frame.origin.x=frame.size.width/2;frame.origin.y=frame.size.height/2;frame.size.width=1;frame.size.height=1;
        vc.popoverPresentationController.sourceRect=frame;
        [self presentViewController:vc animated:YES completion:nil];
    }else if([@[@"profile",@"settings",@"chat",@"search",@"cancel"] containsObject:action]){
        if(i && self.request)self.request(action,p,i);
        else [self reply:i data:nil error:@"请重新打开研读"];
        return;
    }else if([action isEqualToString:@"speak"]){
        [self.voice stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
        NSString *text=AsString(p[@"text"]);
        if(text.length){
            AVSpeechUtterance *speech=[AVSpeechUtterance speechUtteranceWithString:text];
            speech.voice=[AVSpeechSynthesisVoice voiceWithLanguage:@"zh-CN"];speech.rate=.48f;
            [self.voice speakUtterance:speech];
        }
    }
    [self reply:i data:nil error:nil];
}
- (void)speechSynthesizer:(AVSpeechSynthesizer *)s didFinishSpeechUtterance:(AVSpeechUtterance *)u {
    [[NSOperationQueue mainQueue] addOperationWithBlock:^{[self.browser evaluateJavaScript:@"window.voiceEnded && window.voiceEnded()" completionHandler:nil];}];
}
- (void)previewControllerDidDismiss:(QLPreviewController *)controller {
    self.previewURL=nil;
    [self syncPDFReading];
}
- (NSInteger)numberOfPreviewItemsInPreviewController:(QLPreviewController *)q{return self.previewURL?1:0;}
- (id<QLPreviewItem>)previewController:(QLPreviewController *)q previewItemAtIndex:(NSInteger)index{return self.previewURL;}
- (void)stage:(NSURL *)url request:(NSNumber *)rid {
    BOOL scoped=[url startAccessingSecurityScopedResource];
    [self.io addOperationWithBlock:^{@autoreleasepool{
        NSDictionary *item=StagePDF(url);
        if(scoped)[url stopAccessingSecurityScopedResource];
        if(!item[@"error"])RemoveOpenInCopy(url);
        if(rid){[self reply:rid data:item error:item[@"error"]];return;}
        [[NSOperationQueue mainQueue] addOperationWithBlock:^{
            [self.incoming addObject:item];
            [self.browser evaluateJavaScript:@"window.ydIncoming && window.ydIncoming()" completionHandler:nil];
        }];
    }}];
}
- (BOOL)openPDFURL:(NSURL *)url {
    if(!url.isFileURL || ![url.pathExtension.lowercaseString isEqualToString:@"pdf"])return NO;
    (void)self.view; // ensure the queue exists even at cold launch
    double now=[NSDate timeIntervalSinceReferenceDate];
    if([self.lastImport isEqualToString:url.path] && now-self.lastImportTime<2)return YES;
    self.lastImport=url.path;self.lastImportTime=now;
    [self stage:url request:nil];return YES;
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    [self reply:self.pickerID data:nil error:nil];self.pickerID=nil;
}
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSNumber *rid=self.pickerID;self.pickerID=nil;
    NSURL *src=urls.firstObject;NSString *ext=src.pathExtension.lowercaseString;
    if(!src||!src.path.length||![@[@"pdf",@"docx",@"pptx",@"xlsx",@"txt",@"md",@"epub",@"csv",@"tsv"] containsObject:ext?:@""]){
        [self reply:rid data:nil error:@"请选择 PDF、现代 Office、EPUB 或文本文件"];return;
    }
    if([ext isEqualToString:@"pdf"]){[self stage:src request:rid];return;}
    [self.io addOperationWithBlock:^{@autoreleasepool{
        NSFileManager *fm=[NSFileManager defaultManager];
        NSNumber *fileSize=AsNumber([fm attributesOfItemAtPath:src.path error:nil][NSFileSize]);
        if(!fileSize||fileSize.unsignedLongLongValue>32000000||!fileSize.unsignedLongLongValue){
            [self reply:rid data:nil error:@"请选择非空且不超过 32 MB 的文件"];return;
        }
        NSString *name=[NSString stringWithFormat:@"document-%@.%@",[NSUUID UUID].UUIDString,ext];
        NSString *dest=Path(name);
        if(!dest||![fm copyItemAtPath:src.path toPath:dest error:nil]){
            [self reply:rid data:nil error:@"文件导入失败"];return;
        }
        NSMutableDictionary *out=[NSMutableDictionary dictionary];out[@"name"]=src.lastPathComponent?:name;out[@"file"]=name;
        NSString *error=nil;
        NSData *bytes=[NSData dataWithContentsOfFile:dest];
        if(!bytes)error=@"无法读取副本";else out[@"base64"]=[bytes base64EncodedStringWithOptions:0];
        if(error)[fm removeItemAtPath:dest error:nil];
        [self reply:rid data:error?nil:out error:error];
    }}];
}
@end
