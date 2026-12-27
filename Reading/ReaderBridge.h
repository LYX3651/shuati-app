#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN
@interface YDReaderController : UIViewController
@property(nonatomic,copy,nullable) void (^pdfReadingChanged)(BOOL reading);
@property(nonatomic,copy,nullable) void (^request)(NSString *, NSDictionary<NSString *,id> *, NSNumber *);
- (void)reply:(NSNumber *)requestID data:(nullable id)data error:(nullable NSString *)error NS_SWIFT_NAME(reply(_:data:error:));
- (BOOL)openPDFURL:(NSURL *)url NS_SWIFT_NAME(openPDF(_:));
- (void)becameActive;
- (void)setReaderVisible:(BOOL)visible NS_SWIFT_NAME(setVisible(_:));
@end
NS_ASSUME_NONNULL_END
