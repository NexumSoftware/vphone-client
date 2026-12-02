#import "RemoteViewController.h"

@interface RemoteViewController ()
@property (nonatomic, strong) UITextField *hostField;
@property (nonatomic, strong) UITextField *portField;
@property (nonatomic, strong) UITextField *tokenField;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIImageView *screenView;
@property (nonatomic, strong) NSTimer *refreshTimer;
@property (nonatomic) BOOL refreshing;
@property (nonatomic) CGSize guestSize;
@end

@implementation RemoteViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    CGFloat w = self.view.bounds.size.width;
    self.hostField = [self field:@"Mac IP address" value:[defaults stringForKey:@"host"] ?: @"192.168.1.2" y:35];
    self.portField = [self field:@"HTTP port" value:[defaults stringForKey:@"port"] ?: @"8788" y:79];
    self.tokenField = [self field:@"Bridge token" value:[defaults stringForKey:@"token"] ?: @"" y:123];
    self.tokenField.secureTextEntry = YES;
    UIButton *connect = [UIButton buttonWithType:UIButtonTypeRoundedRect];
    connect.frame = CGRectMake(12, 169, w-24, 38);
    [connect setTitle:@"Connect" forState:UIControlStateNormal];
    [connect addTarget:self action:@selector(connectPressed) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:connect];
    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectMake(12, 207, w-24, 24)];
    self.statusLabel.textColor = [UIColor whiteColor];
    self.statusLabel.font = [UIFont systemFontOfSize:12];
    self.statusLabel.text = @"Disconnected";
    [self.view addSubview:self.statusLabel];
    self.screenView = [[UIImageView alloc] initWithFrame:CGRectMake(0, 235, w, self.view.bounds.size.height-235)];
    self.screenView.backgroundColor = [UIColor blackColor];
    self.screenView.contentMode = UIViewContentModeScaleAspectFit;
    self.screenView.userInteractionEnabled = YES;
    [self.view addSubview:self.screenView];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(screenTapped:)];
    [self.screenView addGestureRecognizer:tap];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(screenPanned:)];
    [self.screenView addGestureRecognizer:pan];
}
- (UITextField *)field:(NSString *)placeholder value:(NSString *)value y:(CGFloat)y {
    UITextField *field = [[UITextField alloc] initWithFrame:CGRectMake(12,y,self.view.bounds.size.width-24,36)];
    field.backgroundColor = [UIColor whiteColor]; field.text = value; field.placeholder = placeholder;
    field.borderStyle = UITextBorderStyleRoundedRect; field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    field.autocorrectionType = UITextAutocorrectionTypeNo; field.font = [UIFont systemFontOfSize:14];
    [self.view addSubview:field]; return field;
}
- (void)connectPressed {
    [[NSUserDefaults standardUserDefaults] setObject:self.hostField.text forKey:@"host"];
    [[NSUserDefaults standardUserDefaults] setObject:self.portField.text forKey:@"port"];
    [[NSUserDefaults standardUserDefaults] setObject:self.tokenField.text forKey:@"token"];
    [self.view endEditing:YES];
    [self.refreshTimer invalidate];
    self.statusLabel.text = @"Connecting…";
    [self fetchSnapshot];
    self.refreshTimer = [NSTimer scheduledTimerWithTimeInterval:0.5 target:self selector:@selector(fetchSnapshot) userInfo:nil repeats:YES];
}
- (NSURL *)urlForPath:(NSString *)path {
    NSString *host = [self.hostField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *port = self.portField.text.length ? self.portField.text : @"8788";
    NSString *escaped = [host stringByAddingPercentEscapesUsingEncoding:NSUTF8StringEncoding];
    return [NSURL URLWithString:[NSString stringWithFormat:@"http://%@:%@%@", escaped, port, path]];
}
- (NSMutableURLRequest *)requestForPath:(NSString *)path method:(NSString *)method {
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[self urlForPath:path] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:3.0];
    request.HTTPMethod = method;
    [request setValue:self.tokenField.text forHTTPHeaderField:@"X-VPhone-Token"];
    return request;
}
- (void)fetchSnapshot {
    if (self.refreshing || !self.hostField.text.length || !self.tokenField.text.length) return;
    self.refreshing = YES;
    NSMutableURLRequest *request = [self requestForPath:@"/legacy/snapshot" method:@"GET"];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        NSURLResponse *response = nil; NSError *error = nil;
        NSData *data = [NSURLConnection sendSynchronousRequest:request returningResponse:&response error:&error];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.refreshing = NO;
            if (data.length && [(NSHTTPURLResponse *)response statusCode] == 200) {
                UIImage *image = [UIImage imageWithData:data];
                if (image) { self.screenView.image = image; self.statusLabel.text = @"Connected · LAN"; }
            } else if (error) { self.statusLabel.text = @"Reconnecting…"; }
            else { self.statusLabel.text = @"Bridge error · check IP, port and token"; }
        });
    });
}
- (CGPoint)guestPointForLocation:(CGPoint)p {
    UIImage *image = self.screenView.image;
    if (!image) return CGPointZero;
    CGSize view = self.screenView.bounds.size;
    CGFloat scale = MIN(view.width/image.size.width, view.height/image.size.height);
    CGFloat ox = (view.width-image.size.width*scale)/2.0;
    CGFloat oy = (view.height-image.size.height*scale)/2.0;
    CGFloat x = (p.x-ox)/(image.size.width*scale);
    CGFloat y = (p.y-oy)/(image.size.height*scale);
    x = MAX(0, MIN(1, x)); y = MAX(0, MIN(1, y));
    return CGPointMake(x*(self.guestSize.width ?: 640), y*(self.guestSize.height ?: 960));
}
- (void)sendCommand:(NSDictionary *)command {
    NSMutableURLRequest *request = [self requestForPath:@"/legacy/command" method:@"POST"];
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:command options:0 error:nil];
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        [NSURLConnection sendSynchronousRequest:request returningResponse:nil error:nil];
    });
}
- (void)screenTapped:(UITapGestureRecognizer *)gesture {
    CGPoint p = [self guestPointForLocation:[gesture locationInView:self.screenView]];
    [self sendCommand:@{@"t":@"tap",@"x":@(p.x),@"y":@(p.y)}];
}
- (void)screenPanned:(UIPanGestureRecognizer *)gesture {
    CGPoint p = [self guestPointForLocation:[gesture locationInView:self.screenView]];
    NSString *phase = gesture.state == UIGestureRecognizerStateBegan ? @"down" : (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled ? @"up" : @"move");
    [self sendCommand:@{@"t":@"touch",@"phase":phase,@"id":@0,@"x":@(p.x),@"y":@(p.y)}];
}
- (BOOL)prefersStatusBarHidden { return YES; }
- (void)dealloc { [self.refreshTimer invalidate]; }
@end
