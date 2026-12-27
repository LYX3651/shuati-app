static NSString *const YDTitleType=@"com.shuati.reader.pdf-title";
static NSString *const YDPDFType=@"com.adobe.pdf";
static const NSUInteger YDTransferLimit=24000000;
static BOOL YDHasTransfer(void){
    return [[UIPasteboard generalPasteboard] containsPasteboardTypes:@[YDTitleType]];
}
