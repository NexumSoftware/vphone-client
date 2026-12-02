#import "LegacyCameraForwarder.h"
#import <UIKit/UIKit.h>
#import <CoreImage/CoreImage.h>
#import <CoreVideo/CoreVideo.h>

@interface LegacyCameraForwarder ()
@property(nonatomic,strong) AVCaptureSession *session;
@property(nonatomic,strong) AVCaptureVideoDataOutput *output;
@property(nonatomic,strong) dispatch_queue_t queue;
@property(nonatomic) NSUInteger frameCounter;
@property(nonatomic) BOOL running;
@end

@implementation LegacyCameraForwarder
- (BOOL)startWithPosition:(AVCaptureDevicePosition)position {
    [self stop];
    AVCaptureDevice *selected=nil;
    for(AVCaptureDevice *device in [AVCaptureDevice devicesWithMediaType:AVMediaTypeVideo]) {
        if(device.position==position) { selected=device; break; }
    }
    if(!selected) return NO;
    NSError *error=nil;
    AVCaptureDeviceInput *input=[AVCaptureDeviceInput deviceInputWithDevice:selected error:&error];
    if(!input) return NO;
    self.session=[[AVCaptureSession alloc] init];
    if([self.session canSetSessionPreset:AVCaptureSessionPreset640x480])
        self.session.sessionPreset=AVCaptureSessionPreset640x480;
    if(![self.session canAddInput:input]) { self.session=nil; return NO; }
    [self.session addInput:input];
    self.output=[[AVCaptureVideoDataOutput alloc] init];
    self.output.videoSettings=@{(id)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_32BGRA)};
    self.output.alwaysDiscardsLateVideoFrames=YES;
    self.queue=dispatch_queue_create("com.vphone.legacy.camera", DISPATCH_QUEUE_SERIAL);
    [self.output setSampleBufferDelegate:self queue:self.queue];
    if(![self.session canAddOutput:self.output]) { self.session=nil; return NO; }
    [self.session addOutput:self.output];
    self.frameCounter=0;
    self.running=YES;
    [self.session startRunning];
    return YES;
}
- (void)stop {
    self.running=NO;
    if(self.session)[self.session stopRunning];
    if(self.output)[self.output setSampleBufferDelegate:nil queue:NULL];
    self.session=nil; self.output=nil; self.queue=nil;
}
- (void)captureOutput:(AVCaptureOutput *)captureOutput didOutputSampleBuffer:(CMSampleBufferRef)sampleBuffer fromConnection:(AVCaptureConnection *)connection {
    if(!self.running || (++self.frameCounter % 3)!=0) return;
    CVImageBufferRef pixelBuffer=CMSampleBufferGetImageBuffer(sampleBuffer);
    if(!pixelBuffer) return;
    CIImage *ci=[CIImage imageWithCVPixelBuffer:pixelBuffer];
    static CIContext *context=nil;
    if(!context) context=[CIContext contextWithOptions:nil];
    CGImageRef cg=[context createCGImage:ci fromRect:ci.extent];
    if(!cg) return;
    UIImage *image=[UIImage imageWithCGImage:cg];
    CGImageRelease(cg);
    NSData *jpeg=UIImageJPEGRepresentation(image,0.45);
    if(jpeg && self.frameHandler) self.frameHandler(jpeg);
}
- (void)dealloc { [self stop]; }
@end
