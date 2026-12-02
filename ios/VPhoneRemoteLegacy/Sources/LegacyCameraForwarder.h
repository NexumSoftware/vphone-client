#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>

@interface LegacyCameraForwarder : NSObject <AVCaptureVideoDataOutputSampleBufferDelegate>
@property(nonatomic,copy) void (^frameHandler)(NSData *jpeg);
- (BOOL)startWithPosition:(AVCaptureDevicePosition)position;
- (void)stop;
@end
