#import "RemoteViewController.h"
@interface RemoteViewController ()
@property(nonatomic,strong) UITextField *hostField,*portField,*tokenField;
@property(nonatomic,strong) UILabel *statusLabel;
@property(nonatomic,strong) UIImageView *screenView;
@property(nonatomic,strong) NSTimer *refreshTimer;
@property(nonatomic) BOOL refreshing;
@property(nonatomic) CGSize guestSize;
@end
@implementation RemoteViewController
- (void)viewDidLoad {
 [super viewDidLoad]; self.view.backgroundColor=[UIColor colorWithWhite:.08 alpha:1];
 NSUserDefaults *d=[NSUserDefaults standardUserDefaults]; CGFloat w=self.view.bounds.size.width;
 self.hostField=[self field:@"Mac IP address" value:[d stringForKey:@"host"]?:@"192.168.1.2" y:28];
 self.portField=[self field:@"HTTP port" value:[d stringForKey:@"port"]?:@"8788" y:68];
 self.tokenField=[self field:@"Bridge token" value:[d stringForKey:@"token"]?:@"" y:108]; self.tokenField.secureTextEntry=YES;
 UIButton *b=[UIButton buttonWithType:UIButtonTypeRoundedRect];b.frame=CGRectMake(12,150,w-24,36);[b setTitle:@"Connect" forState:UIControlStateNormal];[b addTarget:self action:@selector(connectPressed) forControlEvents:UIControlEventTouchUpInside];[self.view addSubview:b];
 self.statusLabel=[[UILabel alloc]initWithFrame:CGRectMake(12,188,w-24,24)];self.statusLabel.textColor=[UIColor whiteColor];self.statusLabel.font=[UIFont systemFontOfSize:12];self.statusLabel.text=@"Disconnected";[self.view addSubview:self.statusLabel];
 self.screenView=[[UIImageView alloc]initWithFrame:CGRectMake(0,216,w,self.view.bounds.size.height-216)];self.screenView.backgroundColor=[UIColor blackColor];self.screenView.contentMode=UIViewContentModeScaleAspectFit;self.screenView.userInteractionEnabled=YES;[self.view addSubview:self.screenView];
 [self.screenView addGestureRecognizer:[[UITapGestureRecognizer alloc]initWithTarget:self action:@selector(screenTapped:)]];
 [self.screenView addGestureRecognizer:[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(screenPanned:)]];
}
- (UITextField *)field:(NSString *)p value:(NSString *)v y:(CGFloat)y {UITextField*f=[[UITextField alloc]initWithFrame:CGRectMake(12,y,self.view.bounds.size.width-24,34)];f.backgroundColor=[UIColor whiteColor];f.text=v;f.placeholder=p;f.borderStyle=UITextBorderStyleRoundedRect;f.autocapitalizationType=UITextAutocapitalizationTypeNone;f.autocorrectionType=UITextAutocorrectionTypeNo;f.font=[UIFont systemFontOfSize:14];[self.view addSubview:f];return f;}
- (void)connectPressed {NSUserDefaults*d=[NSUserDefaults standardUserDefaults];[d setObject:self.hostField.text forKey:@"host"];[d setObject:self.portField.text forKey:@"port"];[d setObject:self.tokenField.text forKey:@"token"];[self.view endEditing:YES];[self.refreshTimer invalidate];self.statusLabel.text=@"Connecting…";[self fetchSnapshot];self.refreshTimer=[NSTimer scheduledTimerWithTimeInterval:.5 target:self selector:@selector(fetchSnapshot) userInfo:nil repeats:YES];}
- (NSURL *)urlForPath:(NSString *)path {NSString*h=[self.hostField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];NSString*p=self.portField.text.length?self.portField.text:@"8788";return [NSURL URLWithString:[NSString stringWithFormat:@"http://%@:%@%@",h,p,path]];}
- (NSMutableURLRequest *)requestForPath:(NSString *)path method:(NSString *)method {NSMutableURLRequest*r=[NSMutableURLRequest requestWithURL:[self urlForPath:path] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:4];r.HTTPMethod=method;[r setValue:self.tokenField.text forHTTPHeaderField:@"X-VPhone-Token"];return r;}
- (void)fetchSnapshot {if(self.refreshing||!self.hostField.text.length||!self.tokenField.text.length)return;self.refreshing=YES;NSMutableURLRequest*r=[self requestForPath:@"/legacy/snapshot" method:@"GET"];dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH,0),^{NSURLResponse*response=nil;NSError*error=nil;NSData*data=[NSURLConnection sendSynchronousRequest:r returningResponse:&response error:&error];dispatch_async(dispatch_get_main_queue(),^{self.refreshing=NO;if(data.length&&[(NSHTTPURLResponse*)response statusCode]==200){UIImage*image=[UIImage imageWithData:data];if(image){self.screenView.image=image;NSDictionary*h=[(NSHTTPURLResponse*)response allHeaderFields];self.guestSize=CGSizeMake([[h objectForKey:@"X-screen-width"]doubleValue],[[h objectForKey:@"X-screen-height"]doubleValue]);self.statusLabel.text=@"Connected · LAN · JPEG refresh";}}else self.statusLabel.text=error?@"Reconnecting…":@"Bridge error · check settings";});});}
- (CGPoint)guestPointForLocation:(CGPoint)p {UIImage*i=self.screenView.image;if(!i)return CGPointZero;CGSize v=self.screenView.bounds.size;CGFloat s=MIN(v.width/i.size.width,v.height/i.size.height);CGFloat ox=(v.width-i.size.width*s)/2,oy=(v.height-i.size.height*s)/2;CGFloat x=MAX(0,MIN(1,(p.x-ox)/(i.size.width*s))),y=MAX(0,MIN(1,(p.y-oy)/(i.size.height*s)));return CGPointMake(x*(self.guestSize.width>0?self.guestSize.width:640),y*(self.guestSize.height>0?self.guestSize.height:960));}
- (void)sendCommand:(NSDictionary*)c {NSMutableURLRequest*r=[self requestForPath:@"/legacy/command" method:@"POST"];r.HTTPBody=[NSJSONSerialization dataWithJSONObject:c options:0 error:nil];[r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0),^{[NSURLConnection sendSynchronousRequest:r returningResponse:nil error:nil];});}
- (void)screenTapped:(UITapGestureRecognizer*)g {CGPoint p=[self guestPointForLocation:[g locationInView:self.screenView]];[self sendCommand:@{@"t":@"tap",@"x":@(p.x),@"y":@(p.y)}];}
- (void)screenPanned:(UIPanGestureRecognizer*)g {CGPoint p=[self guestPointForLocation:[g locationInView:self.screenView]];NSString*phase=g.state==UIGestureRecognizerStateBegan?@"down":((g.state==UIGestureRecognizerStateEnded||g.state==UIGestureRecognizerStateCancelled)?@"up":@"move");[self sendCommand:@{@"t":@"touch",@"phase":phase,@"id":@0,@"x":@(p.x),@"y":@(p.y)}];}
- (BOOL)prefersStatusBarHidden{return YES;}
- (void)dealloc{[self.refreshTimer invalidate];}
@end
