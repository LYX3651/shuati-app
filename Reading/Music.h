#pragma once
static const unsigned long long ydSongLimit=256000000;

typedef void (^YDMusicReply)(id,NSString *);
static NSURL *ydMusicDir(void){
    return [NSURL fileURLWithPath:[Folder() stringByAppendingPathComponent:@"Music"] isDirectory:YES];
}
static NSURL *ydSong(NSDictionary *t){
    NSString *name=AsString(t[@"id"]);
    if(!name.length||![name isEqual:name.lastPathComponent]||[name containsString:@".."]||[name hasSuffix:@".plist"])return nil;
    return [ydMusicDir() URLByAppendingPathComponent:name];
}
// Run on a worker queue, return only a local identifier and display metadata to the page.
static NSDictionary *ydImportSong(NSURL *src,NSString *custom){
    NSString *ext=src.pathExtension.lowercaseString;
    if(![@[@"mp3",@"wav",@"wave",@"m4a",@"aac",@"flac",@"aif",@"aiff",@"caf",@"alac"] containsObject:ext])return nil;
    NSFileManager *fs=NSFileManager.defaultManager;
    NSDictionary *attr=[fs attributesOfItemAtPath:src.path error:nil];
    if(![attr.fileType isEqual:NSFileTypeRegular]||!attr.fileSize||attr.fileSize>ydSongLimit)return nil;
    NSString *key=NSUUID.UUID.UUIDString;
    NSURL *out=[ydMusicDir() URLByAppendingPathComponent:[key stringByAppendingPathExtension:ext]];
    if(![fs copyItemAtURL:src toURL:out error:nil])return nil;
    AVAudioPlayer *audio=[[AVAudioPlayer alloc] initWithContentsOfURL:out error:nil];
    double duration=audio.duration;
    if(!isfinite(duration)||duration<=0){[fs removeItemAtURL:out error:nil];return nil;}
    return @{@"title":custom?:src.lastPathComponent.stringByDeletingPathExtension,@"id":out.lastPathComponent,
             @"length":@(duration),@"format":ext.uppercaseString};
}

@interface YDMusic : NSObject <UIDocumentPickerDelegate,AVAudioPlayerDelegate>
@property(nonatomic,strong) NSMutableArray *tracks;
@property(nonatomic,strong) AVAudioPlayer *player;
@property(nonatomic,copy) YDMusicReply pending;
@property(nonatomic,copy) NSString *selected;
@property(nonatomic,copy) NSString *status;
@property(nonatomic) float level;
-(void)handle:(NSDictionary *)p host:(UIViewController *)host reply:(YDMusicReply)done;
@end
@implementation YDMusic
-(NSURL *)catalog {return [ydMusicDir() URLByAppendingPathComponent:@"library.plist"];}
-(instancetype)init {
    if((self=[super init])){
        [NSFileManager.defaultManager createDirectoryAtURL:ydMusicDir() withIntermediateDirectories:YES attributes:nil error:nil];
        NSDictionary *saved=[NSDictionary dictionaryWithContentsOfURL:self.catalog];
        _tracks=[NSMutableArray array];
        for(NSDictionary *t in saved[@"songs"])if(ydSong(t))[_tracks addObject:t];
        _selected=saved[@"last"]?:[_tracks.firstObject objectForKey:@"id"];
        _level=saved[@"volume"]?[saved[@"volume"] floatValue]:.45;
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(route:) name:AVAudioSessionRouteChangeNotification object:nil];
    }
    return self;
}
-(void)route:(NSNotification *)note {
    if([note.userInfo[AVAudioSessionRouteChangeReasonKey] integerValue]==AVAudioSessionRouteChangeReasonOldDeviceUnavailable)
        dispatch_async(dispatch_get_main_queue(),^{[self.player pause];});
}
-(BOOL)save {
    return [@{@"songs":self.tracks,@"last":self.selected?:@"",@"volume":@(self.level)} writeToURL:self.catalog atomically:YES];
}
-(NSDictionary *)state:(BOOL)full {
    NSMutableDictionary *state=[@{@"selected":self.selected?:@"",@"playing":@(self.player.isPlaying),
      @"volume":@(self.level),@"position":@(self.player.currentTime),@"status":self.status?:@""} mutableCopy];
    if(full)state[@"tracks"]=[self.tracks copy];
    return state;
}
-(NSInteger)indexOf:(NSString *)name {
    NSInteger i=0;for(NSDictionary *t in self.tracks){if([t[@"id"] isEqual:name])return i;i++;}return -1;
}
-(NSString *)play:(NSInteger)i {
    if(i<0||i>=(NSInteger)self.tracks.count)return @"请先导入音乐";
    NSDictionary *track=self.tracks[i];
    if(!self.player||![track[@"id"] isEqual:self.selected]){
        AVAudioPlayer *next=[[AVAudioPlayer alloc] initWithContentsOfURL:ydSong(track) error:nil];
        if(!next)return @"歌曲已损坏或丢失，请重新导入";
        [self.player stop];self.player=next;next.delegate=self;
        self.selected=track[@"id"];[self save];
    }
    AVAudioSession *session=AVAudioSession.sharedInstance;
    [session setCategory:AVAudioSessionCategoryPlayback error:nil];
    [session setActive:YES error:nil];
    self.player.volume=self.level;
    return [self.player play]?nil:@"播放失败，请检查音频输出";
}
-(void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    if(player!=self.player||!self.tracks.count)return;
    player.currentTime=0;
    if(flag)[self play:([self indexOf:self.selected]+1)%self.tracks.count];
}
-(void)endImport:(NSString *)error {
    YDMusicReply done=self.pending;self.pending=nil;self.status=nil;
    if(done)done([self state:YES],error);
}
-(void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {[self endImport:nil];}
-(void)receive:(NSArray<NSURL *> *)urls title:(NSString *)title {
    self.status=@"正在检查音频…";
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        NSMutableArray *items=[NSMutableArray array];
        for(NSURL *src in urls)@autoreleasepool {
            BOOL scoped=[src startAccessingSecurityScopedResource];
            NSDictionary *t=ydImportSong(src,title);
            if(scoped)[src stopAccessingSecurityScopedResource];
            if(title)[NSFileManager.defaultManager removeItemAtURL:src error:nil];
            if(t)[items addObject:t];
        }
        dispatch_async(dispatch_get_main_queue(),^{
            [self.tracks addObjectsFromArray:items];
            if(!self.selected.length)self.selected=[self.tracks.firstObject objectForKey:@"id"];
            if(![self save]){
                [self.tracks removeObjectsInArray:items];
                if(!self.tracks.count)self.selected=nil;
                for(NSDictionary *t in items)[NSFileManager.defaultManager removeItemAtURL:ydSong(t) error:nil];
                [self endImport:@"曲库保存失败，请检查可用空间"];return;
            }
            [self endImport:items.count==urls.count?nil:[NSString stringWithFormat:@"已导入 %lu 首，%lu 首失败。请检查文件格式或 256 MB 上限。",(unsigned long)items.count,(unsigned long)(urls.count-items.count)]];
        });
    });
}
-(void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    [self receive:urls title:nil];
}
-(void)handle:(NSDictionary *)p host:(UIViewController *)host reply:(YDMusicReply)done {
    NSString *op=AsString(p[@"op"]),*track=AsString(p[@"id"]);
    double value=AsNumber(p[@"value"]).doubleValue;
    NSInteger i=[self indexOf:track.length?track:self.selected],n=self.tracks.count;
    NSString *error=nil;
    if([op isEqual:@"pick"]){
        if(self.pending||host.presentedViewController){done(nil,@"请先完成当前导入");return;}
        self.pending=done;
        self.status=@"正在选择文件…";
        UIDocumentPickerViewController *picker=[[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.audio"] inMode:UIDocumentPickerModeImport];
        picker.delegate=self;picker.allowsMultipleSelection=YES;
        [host presentViewController:picker animated:YES completion:nil];
        return;
    }
    if([op isEqual:@"volume"]){self.level=fmax(0,fmin(1,value));self.player.volume=self.level;if([p[@"commit"] isEqual:@YES])[self save];}
    if([op isEqual:@"seek"]&&i>=0){
        if(!self.player){
            self.player=[[AVAudioPlayer alloc] initWithContentsOfURL:ydSong(self.tracks[i]) error:nil];self.player.delegate=self;
        }
        self.player.currentTime=fmax(0,fmin(value,self.player.duration));
    }
    if([op isEqual:@"toggle"]&&self.player.isPlaying)[self.player pause];
    else if([op isEqual:@"play"]||[op isEqual:@"toggle"])error=[self play:i];
    else if(([op isEqual:@"prev"]||[op isEqual:@"next"])&&n)error=[self play:(n+i+([op isEqual:@"next"]?1:-1))%n];
    else if([op isEqual:@"delete"]&&track.length&&i>=0){
        NSDictionary *t=self.tracks[i];NSString *old=self.selected;
        [self.tracks removeObjectAtIndex:i];
        BOOL current=[old isEqual:track];
        if(current)self.selected=[self.tracks.firstObject objectForKey:@"id"];
        if([self save]){
            if(current){[self.player stop];self.player=nil;}
            [NSFileManager.defaultManager removeItemAtURL:ydSong(t) error:nil];
        }else{self.selected=old;[self.tracks insertObject:t atIndex:i];error=@"曲库保存失败";}
    }
    done([self state:[op isEqual:@"list"]||[op isEqual:@"delete"]],error);
}
@end
