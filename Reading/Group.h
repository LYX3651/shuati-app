static NSString *SharedFolder(void) {
    NSFileManager *fm=[NSFileManager defaultManager];
    // Unsigned builds have no app group. Optional for teams signing both targets.
    NSString *identifier=[NSBundle.mainBundle objectForInfoDictionaryKey:@"ReadingAppGroup"];
    if(!identifier.length)return nil;
    NSURL *group=[fm containerURLForSecurityApplicationGroupIdentifier:identifier];
    if(!group.path.length)return nil;
    NSString *folder=[group.path stringByAppendingPathComponent:@"PDF-Inbox"];
    return [fm createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:nil]?folder:nil;
}
static BOOL ValidPDFFile(NSString *path){
    NSDictionary *attr=[[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
    unsigned long long n=[attr[NSFileSize] unsignedLongLongValue];
    return [attr[NSFileType] isEqualToString:NSFileTypeRegular] && n>0 && n<=160000000;
}
