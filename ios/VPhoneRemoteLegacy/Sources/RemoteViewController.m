#import "RemoteViewController.h"
#import "LegacyCameraForwarder.h"

@interface LegacyTouchView : UIImageView
@property(nonatomic,copy) void (^touchEvent)(NSArray *events);
@property(nonatomic,strong) NSMutableDictionary *activeTouches;
@property(nonatomic) NSUInteger nextTouchID;
@end
@implementation LegacyTouchView
- (instancetype)initWithFrame:(CGRect)frame { if((self=[super initWithFrame:frame])) self.activeTouches=[NSMutableDictionary dictionary]; return self; }
- (NSDictionary *)eventForTouch:(UITouch *)touch phase:(NSString *)phase {
 CGPoint p=[touch locationInView:self]; NSString *key=[NSString stringWithFormat:@"%p",touch];
 NSNumber *touchID=self.activeTouches[key];
 if(!touchID){self.nextTouchID=(self.nextTouchID%65535)+1;touchID=@(self.nextTouchID);self.activeTouches[key]=touchID;}
 return @{@"id":touchID,@"phase":phase,@"x":@(p.x),@"y":@(p.y)};
}
- (void)emit:(NSSet *)touches phase:(NSString *)phase {
 NSMutableArray *events=[NSMutableArray array];
 for(UITouch*t in touches){[events addObject:[self eventForTouch:t phase:phase]]; if([phase isEqualToString:@"up"]){NSString *key=[NSString stringWithFormat:@"%p",t];[self.activeTouches removeObjectForKey:key];}}
 if(self.touchEvent&&events.count)self.touchEvent(events);
}
- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {[self emit:touches phase:@"down"];}
- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event {[self emit:touches phase:@"move"];}
- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {[self emit:touches phase:@"up"];}
- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {[self emit:touches phase:@"up"];}
@end

@interface RemoteViewController ()
@property(nonatomic,strong) UITextField *hostField,*portField,*tokenField;
@property(nonatomic,strong) UILabel *statusLabel;
@property(nonatomic,strong) LegacyTouchView *screenView;
@property(nonatomic,strong) LegacyCameraForwarder *cameraForwarder;
@property(nonatomic,copy) NSString *activeCamera;
@property(nonatomic,strong) NSTimer *refreshTimer;
@property(nonatomic) BOOL refreshing;
@property(nonatomic) CGSize guestSize;
@property(nonatomic,strong) dispatch_queue_t commandQueue;
@end
@implementation RemoteViewController
- (void)viewDidLoad {
 [super viewDidLoad]; self.commandQueue=dispatch_queue_create("com.vphone.legacy.commands", DISPATCH_QUEUE_SERIAL); self.view.backgroundColor=[UIColor colorWithWhite:.08 alpha:1];
 NSUserDefaults*d=[NSUserDefaults standardUserDefaults];CGFloat w=self.view.bounds.size.width;
 self.hostField=[self field:@"Mac IP address" value:[d stringForKey:@"host"]?:@"192.168.1.2" y:24];
 self.portField=[self field:@"HTTP port" value:[d stringForKey:@"port"]?:@"8788" y:62];
 self.tokenField=[self field:@"Bridge token" value:[d stringForKey:@"token"]?:@"" y:100];self.tokenField.secureTextEntry=YES;
 UIButton*connect=[UIButton buttonWithType:UIButtonTypeRoundedRect];connect.frame=CGRectMake(12,139,w-24,32);[connect setTitle:@"Connect / Reconnect" forState:UIControlStateNormal];[connect addTarget:self action:@selector(connectPressed) forControlEvents:UIControlEventTouchUpInside];[self.view addSubview:connect];
 NSArray*labels=@[@"Home",@"Power",@"Vol −",@"Vol +"];NSArray*keys=@[@"home",@"power",@"voldown",@"volup"];
 CGFloat bw=(w-30)/4;
 for(NSUInteger i=0;i<labels.count;i++){UIButton*b=[UIButton buttonWithType:UIButtonTypeRoundedRect];b.frame=CGRectMake(6+i*(bw+6),174,bw,30);[b setTitle:labels[i] forState:UIControlStateNormal];b.tag=i;[b addTarget:self action:@selector(hardwareKey:) forControlEvents:UIControlEventTouchUpInside];[self.view addSubview:b];}
 UIButton *front=[UIButton buttonWithType:UIButtonTypeRoundedRect];front.frame=CGRectMake(8,207,(w-24)/2,28);[front setTitle:@"Forward Front Camera" forState:UIControlStateNormal];[front addTarget:self action:@selector(startFrontCamera) forControlEvents:UIControlEventTouchUpInside];[self.view addSubview:front];
 UIButton *back=[UIButton buttonWithType:UIButtonTypeRoundedRect];back.frame=CGRectMake(16+(w-24)/2,207,(w-24)/2,28);[back setTitle:@"Forward Back Camera" forState:UIControlStateNormal];[back addTarget:self action:@selector(startBackCamera) forControlEvents:UIControlEventTouchUpInside];[self.view addSubview:back];
 self.statusLabel=[[UILabel alloc]initWithFrame:CGRectMake(12,237,w-24,20)];self.statusLabel.textColor=[UIColor whiteColor];self.statusLabel.font=[UIFont systemFontOfSize:11];self.statusLabel.text=@"Disconnected";[self.view addSubview:self.statusLabel];
 self.screenView=[[LegacyTouchView alloc]initWithFrame:CGRectMake(0,260,w,self.view.bounds.size.height-260)];self.screenView.backgroundColor=[UIColor blackColor];self.screenView.contentMode=UIViewContentModeScaleAspectFit;self.screenView.userInteractionEnabled=YES;self.screenView.multipleTouchEnabled=YES;[self.view addSubview:self.screenView];
 __weak typeof(self) weakSelf=self;
 self.screenView.touchEvent=^(NSArray*events){[weakSelf sendTouchEvents:events];};
}
- (UITextField*)field:(NSString*)p value:(NSString*)v y:(CGFloat)y {UITextField*f=[[UITextField alloc]initWithFrame:CGRectMake(12,y,self.view.bounds.size.width-24,32)];f.backgroundColor=[UIColor whiteColor];f.text=v;f.placeholder=p;f.borderStyle=UITextBorderStyleRoundedRect;f.autocapitalizationType=UITextAutocapitalizationTypeNone;f.autocorrectionType=UITextAutocorrectionTypeNo;f.font=[UIFont systemFontOfSize:13];[self.view addSubview:f];return f;}
- (void)connectPressed {NSUserDefaults*d=[NSUserDefaults standardUserDefaults];[d setObject:self.hostField.text forKey:@"host"];[d setObject:self.portField.text forKey:@"port"];[d setObject:self.tokenField.text forKey:@"token"];[self.view endEditing:YES];[self.refreshTimer invalidate];self.statusLabel.text=@"Connecting…";[self fetchSnapshot];self.refreshTimer=[NSTimer scheduledTimerWithTimeInterval:.5 target:self selector:@selector(fetchSnapshot) userInfo:nil repeats:YES];}
- (NSURL*)urlForPath:(NSString*)path {NSString*h=[self.hostField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];NSString*p=self.portField.text.length?self.portField.text:@"8788";return [NSURL URLWithString:[NSString stringWithFormat:@"http://%@:%@%@",h,p,path]];}
- (NSMutableURLRequest*)requestForPath:(NSString*)path method:(NSString*)method {NSMutableURLRequest*r=[NSMutableURLRequest requestWithURL:[self urlForPath:path] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:4];r.HTTPMethod=method;[r setValue:self.tokenField.text forHTTPHeaderField:@"X-VPhone-Token"];return r;}
- (void)fetchSnapshot {if(self.refreshing||!self.hostField.text.length||!self.tokenField.text.length)return;self.refreshing=YES;NSMutableURLRequest*r=[self requestForPath:@"/legacy/snapshot" method:@"GET"];dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH,0),^{NSURLResponse*response=nil;NSError*error=nil;NSData*data=[NSURLConnection sendSynchronousRequest:r returningResponse:&response error:&error];dispatch_async(dispatch_get_main_queue(),^{self.refreshing=NO;if(data.length&&[(NSHTTPURLResponse*)response statusCode]==200){UIImage*i=[UIImage imageWithData:data];if(i){self.screenView.image=i;NSDictionary*h=[(NSHTTPURLResponse*)response allHeaderFields];self.guestSize=CGSizeMake([[h objectForKey:@"X-screen-width"]doubleValue],[[h objectForKey:@"X-screen-height"]doubleValue]);self.statusLabel.text=@"Connected · LAN · JPEG refresh";}}else self.statusLabel.text=error?@"Reconnecting…":@"Bridge error · check settings";});});}
- (CGPoint)guestPoint:(CGPoint)p {UIImage*i=self.screenView.image;if(!i)return CGPointZero;CGSize v=self.screenView.bounds.size;CGFloat s=MIN(v.width/i.size.width,v.height/i.size.height);CGFloat ox=(v.width-i.size.width*s)/2,oy=(v.height-i.size.height*s)/2;CGFloat x=MAX(0,MIN(1,(p.x-ox)/(i.size.width*s))),y=MAX(0,MIN(1,(p.y-oy)/(i.size.height*s)));return CGPointMake(x*(self.guestSize.width>0?self.guestSize.width:640),y*(self.guestSize.height>0?self.guestSize.height:960));}
- (void)sendTouchEvents:(NSArray*)events {NSMutableArray*out=[NSMutableArray array];for(NSDictionary*e in events){CGPoint p=[self guestPoint:CGPointMake([e[@"x"]doubleValue],[e[@"y"]doubleValue])];[out addObject:@{@"id":e[@"id"],@"phase":e[@"phase"],@"x":@(p.x),@"y":@(p.y)}];} [self sendCommand:@{@"t":@"multiTouch",@"touches":out,@"screen":@NO}];}
- (void)sendCommand:(NSDictionary*)c {
 NSMutableURLRequest*r=[self requestForPath:@"/legacy/command" method:@"POST"];
 r.HTTPBody=[NSJSONSerialization dataWithJSONObject:c options:0 error:nil];
 [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
 // Keep down/move/up batches in order; concurrent requests can otherwise
 // let an up event reach the host before an earlier move.
 dispatch_async(self.commandQueue,^{[NSURLConnection sendSynchronousRequest:r returningResponse:nil error:nil];});
}
- (void)hardwareKey:(UIButton*)sender {NSArray*keys=@[@"home",@"power",@"voldown",@"volup"];[self sendCommand:@{@"t":@"key",@"name":keys[sender.tag],@"screen":@NO}];}
- (void)startFrontCamera {[self startCameraAtPosition:AVCaptureDevicePositionFront name:@"front"];}
- (void)startBackCamera {[self startCameraAtPosition:AVCaptureDevicePositionBack name:@"back"];}
- (void)startCameraAtPosition:(AVCaptureDevicePosition)position name:(NSString*)name {
 if(!self.hostField.text.length||!self.tokenField.text.length){self.statusLabel.text=@"Enter bridge IP and token first";return;}
 if(!self.cameraForwarder)self.cameraForwarder=[[LegacyCameraForwarder alloc]init];
 __weak typeof(self) weakSelf=self;
 self.cameraForwarder.frameHandler=^(NSData *jpeg){[weakSelf sendCameraFrame:jpeg camera:name];};
 if([self.cameraForwarder startWithPosition:position]){self.activeCamera=name;self.statusLabel.text=[NSString stringWithFormat:@"Camera forwarding: %@ · LAN JPEG",name];}
 else self.statusLabel.text=@"Camera unavailable or permission denied";
}
- (void)sendCameraFrame:(NSData*)jpeg camera:(NSString*)camera {
 // AVCapture invokes frameHandler on its capture queue. Read UIKit fields
 // only on the main queue, then let NSURLConnection perform the upload.
 dispatch_async(dispatch_get_main_queue(), ^{
  NSString *path=[NSString stringWithFormat:@"/legacy/camera/frame?camera=%@",camera];
  NSMutableURLRequest *r=[self requestForPath:path method:@"POST"];
  r.HTTPBody=jpeg;
  [r setValue:@"image/jpeg" forHTTPHeaderField:@"Content-Type"];
  [NSURLConnection sendAsynchronousRequest:r queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *response,NSData *data,NSError *error){
   if(error && [self.activeCamera isEqualToString:camera])self.statusLabel.text=@"Camera LAN ingest disconnected";
  }];
 });
}
- (BOOL)prefersStatusBarHidden{return YES;}
- (void)dealloc{[self.refreshTimer invalidate];[self.cameraForwarder stop];}
@end
