#include "Group.h"

static NSString *EntryPath(NSString *root,NSString *ident) {
    if(!root.length || ident.length!=36 || ![[NSUUID alloc] initWithUUIDString:ident])return nil;
    return [root stringByAppendingPathComponent:ident];
}
// A stable file name and a separate acknowledgement make retries idempotent.
// Do not remove the shared copy until reading.json has been written successfully.
static PDFDocument *SharedDocument(NSString *path){
    PDFDocument *doc=[[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:path]];
    return (!doc.pageCount || doc.pageCount>3000 || doc.isLocked)?nil:doc;
}
static BOOL CopyShared(NSString *source,NSString *dest){
    NSFileManager *fm=[NSFileManager defaultManager];
    NSString *tmp=[dest stringByAppendingString:@".tmp"];
    [fm removeItemAtPath:tmp error:nil];
    if([fm copyItemAtPath:source toPath:tmp error:nil] && [fm moveItemAtPath:tmp toPath:dest error:nil])return YES;
    [fm removeItemAtPath:tmp error:nil];return NO;
}
// The extension writes to ".<UUID>" and renames it when complete. An hour-old one was abandoned.
static void SweepInbox(NSString *root,NSString *name){
    if(![name hasPrefix:@"."] || !EntryPath(root,[name substringFromIndex:1]))return;
    NSFileManager *fm=[NSFileManager defaultManager];
    NSString *path=[root stringByAppendingPathComponent:name];
    NSDate *changed=[fm attributesOfItemAtPath:path error:nil][NSFileModificationDate];
    if(changed && changed.timeIntervalSinceNow<-3600)[fm removeItemAtPath:path error:nil];
}
static NSDictionary *Inbox(void){
    NSFileManager *fm=[NSFileManager defaultManager];
    NSString *root=SharedFolder();
    NSMutableArray *out=[NSMutableArray array];
    if(!root)return @{@"available":@NO,@"items":out};
    NSArray *names=[fm contentsOfDirectoryAtPath:root error:nil];
    for(NSUInteger i=0;i<names.count;i++){@autoreleasepool{
        NSString *ident=names[i],*folder=EntryPath(root,ident);
        if(!folder){SweepInbox(root,ident);continue;}
        NSString *source=[folder stringByAppendingPathComponent:@"source.pdf"];
        NSString *title=Text([NSData dataWithContentsOfFile:[folder stringByAppendingPathComponent:@"title"]]);
        NSString *name=[NSString stringWithFormat:@"document-share-%@.pdf",ident];
        NSString *dest=Path(name);
        if(!ValidPDFFile(source) || !title.length){[out addObject:@{@"error":@"收件箱中文件不完整",@"shareID":ident,@"broken":@YES}];continue;}
        PDFDocument *doc=[fm fileExistsAtPath:dest]?SharedDocument(dest):nil;
        if(!doc){
            // Missing, or left damaged by an earlier attempt: take a fresh copy of the shared file.
            [fm removeItemAtPath:dest error:nil];
            if(!CopyShared(source,dest)){[out addObject:@{@"error":@"共享导入失败，请检查空间后重试"}];continue;}
            doc=SharedDocument(dest);
        }
        if(!doc){
            [fm removeItemAtPath:dest error:nil];
            [out addObject:@{@"error":@"收件箱中的 PDF 无法读取",@"shareID":ident,@"broken":@YES}];continue;
        }
        [out addObject:@{@"shareID":ident,@"file":name,@"name":title,@"pageCount":@(doc.pageCount)}];
    }}
    return @{@"available":@YES,@"items":out};
}
static void AckInbox(NSString *ident) {
    NSString *folder=EntryPath(SharedFolder(),ident);
    if(!folder)return;
    NSFileManager *fm=[NSFileManager defaultManager];
    if([fm fileExistsAtPath:Path([NSString stringWithFormat:@"document-share-%@.pdf",ident])])
        [fm removeItemAtPath:folder error:nil];
}
static void DiscardInbox(NSString *ident) {
    NSString *folder=EntryPath(SharedFolder(),ident);
    if(folder)[[NSFileManager defaultManager] removeItemAtPath:folder error:nil];
}
