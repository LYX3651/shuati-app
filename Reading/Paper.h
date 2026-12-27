@interface YDWeb : WKWebView
@property(nonatomic,assign) CGRect pageFrame;
@property(nonatomic,assign) BOOL passPage;
@end
@implementation YDWeb
- (BOOL)pointInside:(CGPoint)p withEvent:(UIEvent*)e {
    CGRect r=self.pageFrame;
    if(self.passPage && p.x>=r.origin.x && p.y>=r.origin.y &&
        p.x<r.origin.x+r.size.width && p.y<r.origin.y+r.size.height)return NO;
    return [super pointInside:p withEvent:e];
}
@end

static BOOL YDValidRect(CGRect r){
    return r.origin.x>-1000000 && r.origin.y>-1000000 && r.origin.x<1000000 &&
        r.origin.y<1000000 && r.size.width>0 && r.size.height>0 &&
        r.size.width<1000000 && r.size.height<1000000;
}
static void YDOutline(PDFOutline *root,PDFDocument *doc,NSMutableArray *entries,NSUInteger depth){
    if(!root || depth>8 || entries.count>=2000)return;
    NSUInteger count=root.numberOfChildren;
    for(NSUInteger i=0;i<count && i<2000 && entries.count<2000;i++){
        PDFOutline *item=[root childAtIndex:i];
        PDFDestination *dest=item.destination;
        if(!dest && [item.action respondsToSelector:@selector(destination)])
            dest=[(id)item.action destination];
        PDFPage *page=dest.page;
        if(page && item.label.length){
            NSUInteger n=[doc indexForPage:page];
            if(n<doc.pageCount)[entries addObject:@{@"name":item.label,@"depth":@(depth),@"page":@(n)}];
        }
        if(depth<8 && item.numberOfChildren)YDOutline(item,doc,entries,depth+1);
    }
}

// Supply positions for rebuilding horizontal reading order only for speech and AI.
static NSDictionary *YDText(PDFPage *page,NSString *raw,NSUInteger start,NSUInteger length) {
    NSMutableArray *bounds=[NSMutableArray array];
    if(start>=raw.length || !length)return [NSDictionary dictionary];
    if(length>raw.length-start)length=raw.length-start;
    if(length>12000)length=12000;
    NSUInteger n=page.numberOfCharacters;
    for(NSUInteger k=start;k<start+length && k<n;k++){
        CGRect rect=[page characterBoundsAtIndex:(NSInteger)k];
        if(YDValidRect(rect)){
            [bounds addObject:@[@(k-start),@(rect.origin.x),@(rect.origin.y+rect.size.height/2),@(rect.size.height),@(rect.size.width)]];
        }
    }
    return @{@"text":[raw substringWithRange:(NSRange){start,length}],@"boxes":bounds};
}

// Handwriting is stored by the page layer. Here it is only displayed over the original.
// The annotation starts at the page origin, so path and page coordinates are the same.
static PDFAnnotation *YDInk(NSDictionary *m,PDFDocument *doc){
    NSUInteger n=[m[@"page"] unsignedIntegerValue];
    NSArray *paths=m[@"paths"],*rgba=m[@"rgba"];
    if(n>=doc.pageCount || !paths.count || rgba.count!=4)return nil;
    CGRect box=[[doc pageAtIndex:n] boundsForBox:1];
    if(!YDValidRect(box))return nil;
    CGRect area={{0,0},{box.origin.x+box.size.width,box.origin.y+box.size.height}};
    if(!YDValidRect(area))return nil;
    PDFAnnotation *a=[[PDFAnnotation alloc] initWithBounds:area forType:PDFAnnotationSubtypeInk withProperties:nil];
    a.color=[UIColor colorWithRed:[rgba[0] doubleValue] green:[rgba[1] doubleValue] blue:[rgba[2] doubleValue] alpha:[rgba[3] doubleValue]];
    PDFBorder *border=[PDFBorder new];border.lineWidth=[m[@"width"] doubleValue];a.border=border;
    for(NSUInteger i=0;i<paths.count;i++){
        NSArray *pts=paths[i];if(pts.count<4)continue;
        UIBezierPath *line=[UIBezierPath bezierPath];
        line.lineCapStyle=1;line.lineJoinStyle=1; // round
        [line moveToPoint:(CGPoint){[pts[0] doubleValue],[pts[1] doubleValue]}];
        for(NSUInteger k=2;k+1<pts.count;k+=2)[line addLineToPoint:(CGPoint){[pts[k] doubleValue],[pts[k+1] doubleValue]}];
        [a addBezierPath:line];
    }
    return a;
}
// One page as an opaque JPEG for the book view. Uses its own document, off the main thread.
static NSDictionary *YDPageImage(PDFDocument *doc,NSUInteger n,double width){
    if(doc.isLocked || n>=doc.pageCount)return nil;
    PDFPage *page=[doc pageAtIndex:n];
    CGRect box=[page boundsForBox:1]; // kPDFDisplayBoxCropBox
    if(!YDValidRect(box))return nil;
    BOOL turned=page.rotation%180!=0;
    double w=turned?box.size.height:box.size.width,h=turned?box.size.width:box.size.height;
    if(width<160)width=160;
    if(width>2600)width=2600;
    double scale=width/w;
    while(w*scale*h*scale>9000000)scale*=.92;
    CGSize size={(double)(long)(w*scale+.5),(double)(long)(h*scale+.5)};
    if(size.width<1 || size.height<1)return nil;
    UIGraphicsImageRendererFormat *format=[UIGraphicsImageRendererFormat preferredFormat];
    format.scale=1;format.opaque=YES;format.preferredRange=2; // standard range
    UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc] initWithSize:size format:format];
    NSData *jpeg=[renderer JPEGDataWithCompressionQuality:.88 actions:^(UIGraphicsImageRendererContext *c){
        [[UIColor whiteColor] setFill];[c fillRect:(CGRect){{0,0},size}];
        CGContextRef g=c.CGContext;
        CGContextTranslateCTM(g,0,size.height);CGContextScaleCTM(g,scale,-scale);
        [page drawWithBox:1 toContext:g];
    }];
    if(!jpeg.length)return nil;
    return @{@"image":[jpeg base64EncodedStringWithOptions:0],@"w":@(w),@"h":@(h),@"rotation":@(page.rotation),
             @"box":@[@(box.origin.x),@(box.origin.y),@(box.size.width),@(box.size.height)]};
}

// Liquid Glass bars under the web toolbars. Real iOS 26 SDK only; the zig and Xcode 13 builds get nil.
#if __has_include(<UIKit/UIKit.h>) && defined(__IPHONE_OS_VERSION_MAX_ALLOWED) && __IPHONE_OS_VERSION_MAX_ALLOWED >= 260000
#define YD_GLASS 1
#endif
static UIView *YDGlassBar(void) {
#ifdef YD_GLASS
    if(@available(iOS 26.0,*)){
        UIVisualEffectView *v=[[UIVisualEffectView alloc] initWithEffect:[UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular]];
        v.userInteractionEnabled=NO;
        return v;
    }
#endif
    return nil;
}

@interface YDPaper : NSObject <PDFViewDelegate>
@property(nonatomic,weak) YDWeb *web;
@property(nonatomic,weak) UIView *host;
@property(nonatomic,strong) PDFView *pdf;
@property(nonatomic,strong) UIView *glassTop,*glassBottom;
@property(nonatomic,copy) NSString *session;
@property(nonatomic,strong) NSMutableArray<PDFAnnotation*> *annotations;
@property(nonatomic,assign) BOOL busy,covered,blocked;
- (void)close;
- (id)command:(NSDictionary*)p path:(NSString*)file;
@end

@implementation YDPaper
- (void)send:(NSDictionary*)data {
    if(!self.pdf || !self.session || self.busy)return;
    NSDictionary *event=@{@"session":self.session,@"data":data};
    NSString *s=Text([NSJSONSerialization dataWithJSONObject:event options:0 error:nil]);
    if(s)[self.web evaluateJavaScript:[NSString stringWithFormat:@"window.ydPaperEvent && window.ydPaperEvent(%@)",s] completionHandler:nil];
}
- (void)pageChanged:(NSNotification*)notification {
    if(self.busy || !self.pdf.currentPage)return;
    NSUInteger page=[self.pdf.document indexForPage:self.pdf.currentPage];
    if(page<self.pdf.document.pageCount)[self send:@{@"type":@"page",@"page":@(page)}];
}
- (void)selectionChanged:(NSNotification*)notification {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(deliverSelection:) object:nil];
    if(self.busy || !self.pdf)return;
    [self performSelector:@selector(deliverSelection:) withObject:nil afterDelay:.075];
}
- (void)deliverSelection:(id)unused {
    if(self.busy || !self.pdf)return;
    PDFSelection *sel=self.pdf.currentSelection;
    NSString *quote=sel.string?:@"";
    if(!quote.length){[self send:@{@"type":@"clear"}];return;}
    NSMutableArray *rects=[NSMutableArray array],*parts=[NSMutableArray array];
    NSArray<PDFSelection*> *lines=[sel selectionsByLine];
    NSUInteger remaining=10000;
    for(NSUInteger i=0;i<sel.pages.count && i<12;i++){
        PDFPage *page=sel.pages[i];
        NSUInteger n=[self.pdf.document indexForPage:page];
        if(n>=self.pdf.document.pageCount)continue;
        NSString *raw=page.string;
        NSUInteger ranges=[sel numberOfTextRangesOnPage:page];
        for(NSUInteger k=0;k<ranges && k<300 && remaining;k++){
            NSRange r=[sel rangeAtIndex:k onPage:page];
            if(!r.length || r.location>=raw.length || r.length>raw.length-r.location)continue;
            if(r.length>remaining)r.length=remaining;
            [parts addObject:YDText(page,raw,r.location,r.length)];remaining-=r.length;
        }
        for(NSUInteger j=0;j<lines.count && rects.count<600;j++){
            PDFSelection *line=lines[j];
            if(![line.pages containsObject:page])continue;
            CGRect r=[line boundsForPage:page];if(!YDValidRect(r))continue;
            [rects addObject:@[@(n),@(r.origin.x),@(r.origin.y),@(r.size.width),@(r.size.height)]];
        }
        if(!lines.count){
            CGRect r=[sel boundsForPage:page];
            if(YDValidRect(r))[rects addObject:@[@(n),@(r.origin.x),@(r.origin.y),@(r.size.width),@(r.size.height)]];
        }
    }
    if(quote.length>10000)quote=[quote substringWithRange:(NSRange){0,10000}];
    [self send:@{@"type":@"selection",@"quote":quote,@"parts":parts,@"rects":rects}];
}
- (void)close {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(deliverSelection:) object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    self.covered=NO;self.blocked=NO;
    self.web.passPage=NO;self.pdf.delegate=nil;
    [self.pdf removeFromSuperview];self.pdf.document=nil;
    [self glass:NO];
    self.pdf=nil;self.session=nil;self.annotations=nil;self.busy=NO;
}
- (void)glassClass:(BOOL)on {
    NSString *js=[NSString stringWithFormat:@"document.documentElement.classList.%@('native-glass')",on?@"add":@"remove"];
    [self.web evaluateJavaScript:js completionHandler:nil];
}
- (void)glass:(BOOL)on {
    if(on==(self.glassTop!=nil))return;
    if(on){
        UIView *a=YDGlassBar(),*b=a?YDGlassBar():nil;
        if(!b)return; // no native glass here; the CSS bars stay opaque enough on their own
        self.glassTop=a;self.glassBottom=b;
        [self.host insertSubview:a belowSubview:self.web];
        [self.host insertSubview:b belowSubview:self.web];
    } else {
        [self.glassTop removeFromSuperview];[self.glassBottom removeFromSuperview];
        self.glassTop=nil;self.glassBottom=nil;
    }
    [self glassClass:on];
}
- (void)routeTouches { self.web.passPage=self.pdf && !self.blocked && !self.covered; }
- (void)marks:(NSArray*)list {
    for(NSUInteger i=0;i<self.annotations.count;i++){
        PDFAnnotation *note=self.annotations[i];[note.page removeAnnotation:note];
    }
    [self.annotations removeAllObjects];
    PDFDocument *doc=self.pdf.document;
    for(NSUInteger i=0;i<list.count;i++){
        NSDictionary *m=list[i];NSString *color=m[@"color"];
        BOOL line=[m[@"kind"] isEqualToString:@"line"];
        CGFloat alpha=line?1:.44;
        UIColor *ink=[UIColor colorWithRed:.98 green:.70 blue:.12 alpha:alpha];
        if([color isEqualToString:@"mint"])ink=[UIColor colorWithRed:.17 green:.77 blue:.52 alpha:alpha];
        if([color isEqualToString:@"sky"])ink=[UIColor colorWithRed:.23 green:.61 blue:1 alpha:alpha];
        if([color isEqualToString:@"rose"])ink=[UIColor colorWithRed:1 green:.35 blue:.46 alpha:alpha];
        if([m[@"kind"] isEqualToString:@"ink"]){
            PDFAnnotation *ink=YDInk(m,doc);
            if(ink){[[doc pageAtIndex:[m[@"page"] unsignedIntegerValue]] addAnnotation:ink];[self.annotations addObject:ink];}
            continue;
        }
        NSArray *rects=m[@"pdfRects"];
        for(NSUInteger j=0;j<rects.count;j++){
            NSArray *r=rects[j];if(r.count!=5)continue;
            NSUInteger n=[r[0] unsignedIntegerValue];if(n>=doc.pageCount)continue;
            CGRect box={{[r[1] doubleValue],[r[2] doubleValue]},{[r[3] doubleValue],[r[4] doubleValue]}};
            if(!YDValidRect(box))continue;
            PDFAnnotation *a=[[PDFAnnotation alloc] initWithBounds:box forType:line?PDFAnnotationSubtypeUnderline:PDFAnnotationSubtypeHighlight withProperties:nil];
            if(a){a.color=ink;[[doc pageAtIndex:n] addAnnotation:a];[self.annotations addObject:a];}
        }
    }
}
- (void)fit:(BOOL)whole {
    PDFPage *page=self.pdf.currentPage?:[self.pdf.document pageAtIndex:0];
    CGRect box=[page boundsForBox:self.pdf.displayBox];
    CGRect v=self.pdf.bounds;
    if(!YDValidRect(box) || v.size.height<64 || v.size.width<64)return;
    if(page.rotation%180!=0){CGFloat w=box.size.width;box.size.width=box.size.height;box.size.height=w;}
    double width=(v.size.width-22)/box.size.width,height=(v.size.height-22)/box.size.height;
    double small=height<width?height:width;
    self.pdf.autoScales=NO;self.pdf.minScaleFactor=small*0.75;
    self.pdf.maxScaleFactor=width*6+2;
    self.pdf.scaleFactor=whole?small:width;
}
- (void)jump:(NSUInteger)n {
    if(n<self.pdf.document.pageCount)[self.pdf goToPage:[self.pdf.document pageAtIndex:n]];
}
- (void)place:(NSDictionary*)p {
    CGFloat width=self.web.bounds.size.width;
    CGFloat scale=[UIScreen mainScreen].scale;if(scale<1)scale=1;
    double top=[p[@"top"] doubleValue],bottom=[p[@"bottom"] doubleValue];
    if(top<0||bottom<=top||bottom>self.web.bounds.size.height+1)return;
    top=(long)(top*scale+.5)/scale;
    bottom=(long)(bottom*scale+.5)/scale;
    self.web.pageFrame=(CGRect){{0,top},{width,bottom-top}};
    self.pdf.frame=self.web.pageFrame;[self.pdf layoutIfNeeded];
    CGFloat height=self.web.bounds.size.height;
    self.glassTop.frame=(CGRect){{0,0},{width,top}};
    self.glassBottom.frame=(CGRect){{0,bottom},{width,height-bottom}};
}
- (id)command:(NSDictionary*)p path:(NSString*)file {
    NSString *op=p[@"op"];
    if([op isEqualToString:@"open"]){
        [self close];self.busy=YES;
        PDFDocument *doc=file?[[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:file]]:nil;
        if(!doc.pageCount||doc.isLocked){[self close];return @{@"error":@"无法打开 PDF 副本，请从文件重新导入。"};}
        self.session=p[@"session"];self.annotations=[NSMutableArray array];
        self.pdf=[[PDFView alloc] initWithFrame:self.web.bounds];
        self.pdf.delegate=self;
        self.pdf.contentScaleFactor=[UIScreen mainScreen].scale;
        self.pdf.displayMode=1; // kPDFDisplaySinglePageContinuous
        self.pdf.backgroundColor=[UIColor colorWithRed:.89 green:.91 blue:.90 alpha:1];
        [self.host insertSubview:self.pdf belowSubview:self.web];
        [self glass:YES];
        [self place:p];
        self.pdf.document=doc;[self.pdf layoutIfNeeded];
        NSUInteger index=[p[@"page"] unsignedIntegerValue];
        if(index>=doc.pageCount)index=0;
        [self jump:index];[self fit:[p[@"whole"] boolValue]];[self jump:index];
        self.blocked=[p[@"blocked"] boolValue];[self routeTouches];
        [self marks:p[@"marks"]];
        NSMutableArray *outline=[NSMutableArray array];YDOutline(doc.outlineRoot,doc,outline,0);
        NSNotificationCenter *nc=[NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(pageChanged:) name:PDFViewPageChangedNotification object:self.pdf];
        [nc addObserver:self selector:@selector(selectionChanged:) name:PDFViewSelectionChangedNotification object:self.pdf];
        self.busy=NO;
        return @{@"count":@(doc.pageCount),@"outline":outline};
    }
    if([op isEqualToString:@"text"]){
        PDFDocument *doc=[self.session isEqualToString:p[@"session"]]?self.pdf.document:nil;
        if(!doc && file)doc=[[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:file]];
        NSUInteger n=[p[@"page"] unsignedIntegerValue];
        if(n>=doc.pageCount)return [NSDictionary dictionary];
        PDFPage *page=[doc pageAtIndex:n];
        NSString *text=page.string;return YDText(page,text,0,text.length);
    }
    if(!self.pdf||![self.session isEqualToString:p[@"session"]])return [NSDictionary dictionary];
    if([op isEqualToString:@"close"])[self close];
    else if([op isEqualToString:@"block"]){self.blocked=[p[@"blocked"] boolValue];[self routeTouches];}
    else if([op isEqualToString:@"cover"]){
        // The book view draws its own pages. Keep this view ready, but hidden and silent.
        self.covered=[p[@"on"] boolValue];self.pdf.hidden=self.covered;[self routeTouches];
        if(self.glassTop){self.glassTop.hidden=self.covered;self.glassBottom.hidden=self.covered;[self glassClass:!self.covered];}
    }
    else if([op isEqualToString:@"clear"])[self.pdf clearSelection];
    else if([op isEqualToString:@"marks"])[self marks:p[@"marks"]];
    else if([op isEqualToString:@"jump"])[self jump:[p[@"page"] unsignedIntegerValue]];
    else if([op isEqualToString:@"resize"]||[op isEqualToString:@"fit"]){
        self.busy=YES;NSUInteger page=[p[@"page"] unsignedIntegerValue];
        [self place:p];[self fit:[p[@"whole"] boolValue]];[self jump:page];self.busy=NO;
    }
    return [NSDictionary dictionary];
}
@end
