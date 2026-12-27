@import UIKit;
@import PDFKit;
#include "../Reading/Group.h"
#include "../Reading/Transfer.h"

// Item provider URLs are valid only inside the callback. Publish a complete
// directory by renaming it on the same volume, and leave the original alone.
static NSString *PublishPDF(NSURL *url,NSString *suggested) {
    if(!url.isFileURL)return @"请分享已下载的 PDF 文件，而不是网页链接。";
    NSString *root=SharedFolder();
    if(!root)return @"group-unavailable";
    NSFileManager *fm=[NSFileManager defaultManager];
    NSString *ident=[NSUUID UUID].UUIDString;
    NSString *tmp=[root stringByAppendingPathComponent:[@"." stringByAppendingString:ident]];
    NSString *path=[tmp stringByAppendingPathComponent:@"source.pdf"];
    BOOL scoped=[url startAccessingSecurityScopedResource];
    BOOL valid=ValidPDFFile(url.path);
    BOOL ok=valid && [fm createDirectoryAtPath:tmp withIntermediateDirectories:NO attributes:nil error:nil]
        && [fm copyItemAtPath:url.path toPath:path error:nil];
    if(scoped)[url stopAccessingSecurityScopedResource];
    if(!valid)return @"请选择非空且不超过 160 MB 的 PDF。";
    NSString *problem=@"未能保存 PDF，请检查剩余存储空间。";
    if(ok){
        PDFDocument *doc=[[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:path]];
        if(!doc.pageCount || doc.pageCount>3000 || doc.isLocked){
            problem=@"需分享未加密且不超过 3000 页的 PDF。";ok=NO;
        }
    }
    NSString *name=suggested.lastPathComponent.length?suggested.lastPathComponent:url.lastPathComponent;
    if(![name.pathExtension.lowercaseString isEqualToString:@"pdf"])name=[name stringByAppendingString:@".pdf"];
    if(ok && [[name dataUsingEncoding:NSUTF8StringEncoding] writeToFile:[tmp stringByAppendingPathComponent:@"title"] atomically:YES]
          && [fm moveItemAtPath:tmp toPath:[root stringByAppendingPathComponent:ident] error:nil])return nil;
    [fm removeItemAtPath:tmp error:nil];return problem;
}
@interface YDImportController:UIViewController
@property(nonatomic,strong) UILabel *label;
@property(nonatomic,strong) UIView *card;
@property(nonatomic,assign) BOOL started;
@end
@implementation YDImportController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor=[UIColor colorWithRed:.97 green:.98 blue:.96 alpha:1];
    CGRect r=self.view.bounds;
#if __has_include(<UIKit/UIKit.h>) && defined(__IPHONE_OS_VERSION_MAX_ALLOWED) && __IPHONE_OS_VERSION_MAX_ALLOWED >= 260000
    if(@available(iOS 26.0,*)){
        UIVisualEffectView *card=[[UIVisualEffectView alloc] initWithEffect:[UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular]];
        CGFloat w=r.size.width-48;if(w>340)w=340;CGFloat h=190;
        card.frame=CGRectMake((r.size.width-w)/2,(r.size.height-h)/2,w,h);
        card.autoresizingMask=UIViewAutoresizingFlexibleLeftMargin|UIViewAutoresizingFlexibleRightMargin|UIViewAutoresizingFlexibleTopMargin|UIViewAutoresizingFlexibleBottomMargin;
        card.layer.cornerRadius=30;card.layer.cornerCurve=kCACornerCurveContinuous;card.clipsToBounds=YES;
        self.card=card;[self.view addSubview:card];
    }
#endif
    self.label=[[UILabel alloc] initWithFrame:r];
    self.label.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    self.label.textAlignment=1;self.label.numberOfLines=0;
    self.label.font=[UIFont systemFontOfSize:18 weight:.3];
    self.label.textColor=[UIColor colorWithRed:.07 green:.34 blue:.29 alpha:1];
    self.label.text=@"研读\n\n正在导入 PDF…";[self.view addSubview:self.label];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect r=self.view.bounds;
    CGFloat w=r.size.width-36;if(w>370)w=370;if(w<90)return;
    CGFloat x=(r.size.width-w)/2,y=(r.size.height-242)/2;
    self.card.frame=(CGRect){{x,y},{w,242}};
    self.label.frame=(CGRect){{x+22,y+10},{w-44,222}};
}
- (void)accept:(NSURL*)url name:(NSString*)suggested {
    NSString *issue=PublishPDF(url,suggested);
    if(![issue isEqualToString:@"group-unavailable"]){[self finish:issue];return;}
    BOOL scope=[url startAccessingSecurityScopedResource];
    NSDictionary *attrs=[[NSFileManager defaultManager] attributesOfItemAtPath:url.path error:nil];
    BOOL allowed=ValidPDFFile(url.path)&&[attrs[NSFileSize] unsignedLongLongValue]<=YDTransferLimit;
    NSData *data=allowed?[NSData dataWithContentsOfFile:url.path]:nil;
    if(scope)[url stopAccessingSecurityScopedResource];
    if(!allowed){[self finish:@"临时传递限 24 MB。较大 PDF 请用「用其他应用打开」选择「刷题」。"];return;}
    if(!data.length||data.length>YDTransferLimit){[self finish:@"文件读取失败，请在微信重新下载后分享。"];return;}
    NSString *name=suggested.lastPathComponent.length?suggested.lastPathComponent:url.lastPathComponent;
    if(![name.pathExtension.lowercaseString isEqualToString:@"pdf"])name=[name stringByAppendingString:@".pdf"];
    [[NSOperationQueue mainQueue] addOperationWithBlock:^{
        self.label.text=@"研读\n\n等待确认";
        UIAlertController *a=[UIAlertController alertControllerWithTitle:@"用本机剪贴板传递 PDF？"
            message:@"当前签名无法使用共享收件箱。继续会替换剪贴板内容，仅在本机保留 5 分钟。请打开「刷题 → 研读」，点「粘贴导入」。" preferredStyle:1];
        [a addAction:[UIAlertAction actionWithTitle:@"取消" style:1 handler:^(UIAlertAction *action){[self complete:nil];}]];
        [a addAction:[UIAlertAction actionWithTitle:@"复制并继续" style:0 handler:^(UIAlertAction *action){
            [[UIPasteboard generalPasteboard] setItems:@[@{YDPDFType:data,YDTitleType:[name dataUsingEncoding:NSUTF8StringEncoding]}]
                options:@{UIPasteboardOptionLocalOnly:@YES,UIPasteboardOptionExpirationDate:[NSDate dateWithTimeIntervalSinceNow:300]}];
            if(!YDHasTransfer()){[self finish:@"复制失败，请用「用其他应用打开」选择「刷题」。"];return;}
            self.label.text=@"已复制 PDF\n\n请在 5 分钟内打开「刷题 → 研读」\n点「粘贴导入」";
            [self performSelector:@selector(complete:) withObject:nil afterDelay:1.6];
        }]];
        [self presentViewController:a animated:YES completion:nil];
    }];
}
- (void)finish:(NSString*)error {
    [[NSOperationQueue mainQueue] addOperationWithBlock:^{
        self.label.text=error?[NSString stringWithFormat:@"导入未完成\n\n%@",error]:@"✓  已加入研读收件箱\n\n回到「刷题 → 研读」后自动入库";
        [self performSelector:@selector(complete:) withObject:nil afterDelay:error?4.0:1.1];
    }];
}
- (void)complete:(id)sender {
    [self.extensionContext completeRequestReturningItems:nil completionHandler:nil];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if(self.started)return;self.started=YES;
    NSArray *items=self.extensionContext.inputItems;
    NSItemProvider *pdf=nil,*file=nil;NSUInteger count=0;
    for(NSUInteger i=0;i<items.count;i++){
        NSExtensionItem *item=items[i];
        for(NSUInteger j=0;j<item.attachments.count;j++){
            NSItemProvider *p=item.attachments[j];
            if([p hasItemConformingToTypeIdentifier:@"com.adobe.pdf"]){pdf=p;count++;}
            else if([p hasItemConformingToTypeIdentifier:@"public.file-url"]){file=p;count++;}
        }
    }
    if(count!=1){[self finish:@"请一次分享一个 PDF 文件。"];return;}
    NSItemProvider *provider=pdf?:file;
    void (^loadURL)(void)=^{
        [provider loadItemForTypeIdentifier:@"public.file-url" options:nil completionHandler:^(id obj,NSError *err){
            NSURL *url=[obj isKindOfClass:[NSURL class]]?obj:nil;
            if([obj isKindOfClass:[NSData class]])url=[NSURL URLWithDataRepresentation:obj relativeToURL:nil];
            [self accept:url name:provider.suggestedName];
        }];
    };
    if(!pdf){loadURL();return;}
    [pdf loadFileRepresentationForTypeIdentifier:@"com.adobe.pdf" completionHandler:^(NSURL *u,NSError *e){
        if(!u && [provider hasItemConformingToTypeIdentifier:@"public.file-url"]){loadURL();return;}
        [self accept:u name:provider.suggestedName];
    }];
}
@end
