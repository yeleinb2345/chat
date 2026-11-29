#import "Platform.h"

// The same application source is compiled by Xcode and by the unsigned arm64 preview builder.
static NSString *S(id v){return [v isKindOfClass:[NSString class]]?v:@"";}
static NSArray *A(id v){return [v isKindOfClass:[NSArray class]]?v:[NSArray array];}
static NSDictionary *D(id v){return [v isKindOfClass:[NSDictionary class]]?v:[NSDictionary dictionary];}
static NSInteger I(id v){return [v respondsToSelector:@selector(integerValue)]?[v integerValue]:0;}
static NSString *when(id n){NSInteger stamp=I(n);return stamp>0?[NSDateFormatter localizedStringFromDate:[NSDate dateWithTimeIntervalSince1970:(double)stamp] dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterShortStyle]:@"";}
typedef void (^SSReply)(NSDictionary *,NSString *);
static NSString *const vault=@"org.signalshore.client.site-session";
static NSMutableDictionary *K(NSString *site){return [@{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,(__bridge id)kSecAttrService:vault,(__bridge id)kSecAttrAccount:site} mutableCopy];}
static BOOL forget(NSString *site){if(!site.length)return YES;int st=SecItemDelete((__bridge CFDictionaryRef)K(site));return st==0||st==-25300;}
static NSString *saved(NSString *site){if(!site.length)return @"";NSMutableDictionary *q=K(site);q[(__bridge id)kSecReturnData]=@YES;q[(__bridge id)kSecMatchLimit]=(__bridge id)kSecMatchLimitOne;CFTypeRef val=0;
    if(SecItemCopyMatching((__bridge CFDictionaryRef)q,&val)!=0||!val)return @"";NSData *b=(__bridge_transfer NSData *)val;return [[NSString alloc] initWithData:b encoding:NSUTF8StringEncoding]?:@"";}
static BOOL storeToken(NSString *site,NSString *token){if(!site.length||!token.length||token.length>1024||!forget(site))return NO;NSMutableDictionary *q=K(site);
    q[(__bridge id)kSecValueData]=[token dataUsingEncoding:NSUTF8StringEncoding];q[(__bridge id)kSecAttrAccessible]=(__bridge id)kSecAttrAccessibleWhenUnlockedThisDeviceOnly;
    return SecItemAdd((__bridge CFDictionaryRef)q,0)==0;}
static NSString *origin(NSString *input){NSString *s=[S(input) stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];NSURLComponents *u=[NSURLComponents componentsWithString:s];
    if(![u.scheme.lowercaseString isEqualToString:@"https"]||!u.host.length||u.user!=nil||u.password!=nil||u.query!=nil||u.fragment!=nil||
        (u.path.length&&![u.path isEqualToString:@"/"])||[s containsString:@"\\"])return nil;
    u.scheme=@"https";u.host=u.host.lowercaseString;u.path=@"";return u.URL.absoluteString;}

@interface SSAPI:NSObject <NSURLSessionTaskDelegate>
@property(copy)NSString *site;
@property(strong)NSURLSession *session;
@property(strong)NSCache *pictures;
@property NSUInteger epoch;
+(instancetype)shared;
-(void)switchSite:(NSString*)s done:(SSReply)cb;
-(void)call:(NSString*)op params:(NSDictionary*)params body:(NSDictionary*)body done:(SSReply)cb;
-(void)image:(NSString*)route done:(void(^)(UIImage*))cb;
-(BOOL)logoutLocal;
@end
@implementation SSAPI
+(instancetype)shared{static SSAPI *one=nil;if(!one)one=[[SSAPI alloc]init];return one;}
-(instancetype)init{self=[super init];if(self){_site=origin([[NSUserDefaults standardUserDefaults]stringForKey:@"shore.origin"])?:@"";[self reset];}return self;}
-(void)reset{self.epoch++;[self.session invalidateAndCancel];NSURLSessionConfiguration *c=[NSURLSessionConfiguration ephemeralSessionConfiguration];
    c.HTTPShouldSetCookies=NO;c.HTTPCookieStorage=nil;c.URLCredentialStorage=nil;c.URLCache=nil;c.timeoutIntervalForRequest=15;c.timeoutIntervalForResource=25;
    self.session=[NSURLSession sessionWithConfiguration:c delegate:self delegateQueue:[NSOperationQueue mainQueue]];self.pictures=[[NSCache alloc]init];self.pictures.totalCostLimit=12*1024*1024;}
-(void)URLSession:(NSURLSession*)session task:(NSURLSessionTask*)task willPerformHTTPRedirection:(NSHTTPURLResponse*)response newRequest:(NSURLRequest*)newReq completionHandler:(void(^)(NSURLRequest*))completionHandler{completionHandler(nil);}
-(void)send:(NSString*)base op:(NSString*)op params:(NSDictionary*)params body:(NSDictionary*)body token:(NSString*)token done:(SSReply)cb{
    if(!base.length){cb(nil,@"先设置你的频岸站点。");return;}NSURLComponents *u=[NSURLComponents componentsWithString:[base stringByAppendingString:@"/native.php"]];
    NSMutableArray *items=[NSMutableArray arrayWithObject:[NSURLQueryItem queryItemWithName:@"op" value:op]];
    for(NSString *k in params)[items addObject:[NSURLQueryItem queryItemWithName:k value:[params[k] description]]];u.queryItems=items;
    NSMutableURLRequest *r=[NSMutableURLRequest requestWithURL:u.URL];[r setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    if(token.length)[r setValue:[@"Bearer " stringByAppendingString:token] forHTTPHeaderField:@"Authorization"];
    if(body){r.HTTPMethod=@"POST";[r setValue:@"application/json; charset=utf-8" forHTTPHeaderField:@"Content-Type"];r.HTTPBody=[NSJSONSerialization dataWithJSONObject:body options:0 error:NULL];}
    NSUInteger epoch=self.epoch;[[self.session dataTaskWithRequest:r completionHandler:^(NSData *data,NSURLResponse *response,NSError *err){
        if(epoch!=self.epoch)return;
        if(err||!data||data.length>4*1024*1024){cb(nil,@"连接失败。请检查网络、HTTPS 证书和站点地址。");return;}
        NSInteger status=[(NSHTTPURLResponse*)response statusCode];NSDictionary *obj=D([NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]);
        if(status<200||status>=300||![obj[@"ok"] isEqual:@YES]||![obj[@"data"] isKindOfClass:[NSDictionary class]]){
            if(status==401 && token.length && [base isEqualToString:self.site] && [saved(base) isEqualToString:token]){forget(base);[self.pictures removeAllObjects];}
            NSString *msg=S(D(obj[@"error"])[@"message"]);cb(nil,msg.length&&msg.length<=240?msg:(status==401?@"登录已失效，请重新登录。":@"站点没有返回可用结果。"));return;}
        cb(obj[@"data"],nil);
    }] resume];}
-(void)switchSite:(NSString*)candidate done:(SSReply)cb{
    NSString *base=origin(candidate);if(!base){cb(nil,@"请输入 HTTPS 根站点，例如 https://community.example.org；不要包含密码、路径或参数。");return;}
    [self send:base op:@"capabilities" params:[NSDictionary dictionary] body:nil token:nil done:^(NSDictionary *d,NSString *e){if(e){cb(nil,e);return;}
        if(I(d[@"api_version"])!=1){cb(nil,@"此服务没有提供受支持的频岸移动 API。");return;}
        if(![base isEqualToString:self.site]){if(!forget(self.site)||!forget(base)){cb(nil,@"设备钥匙串暂不可用；站点未切换。");return;}
            [self reset];self.site=base;[[NSUserDefaults standardUserDefaults]setObject:base forKey:@"shore.origin"];}cb([NSDictionary dictionary],nil);}];}
-(void)call:(NSString*)op params:(NSDictionary*)params body:(NSDictionary*)body done:(SSReply)cb{
    NSString *base=self.site;NSString *token=[op isEqualToString:@"login"]?nil:saved(base);
    [self send:base op:op params:params?:[NSDictionary dictionary] body:body token:token done:^(NSDictionary*d,NSString*e){if(!e&&[op isEqualToString:@"login"]){
        if(!storeToken(base,S(d[@"token"]))){cb(nil,@"无法将本站会话安全存入设备钥匙串。");return;}[self.pictures removeAllObjects];}
        cb(d,e);}];}
-(BOOL)logoutLocal{BOOL ok=forget(self.site);if(ok)[self reset];return ok;}
-(void)image:(NSString*)route done:(void(^)(UIImage*))cb{
    if(!self.site.length||!route.length||route.length>128){cb(nil);return;}
    NSRegularExpression *rx=[NSRegularExpression regularExpressionWithPattern:@"^/native[.]php[?]op=(media|avatar)&id=[1-9][0-9]*$" options:0 error:NULL];
    if([rx numberOfMatchesInString:route options:0 range:NSMakeRange(0,route.length)]!=1){cb(nil);return;}
    UIImage *old=[self.pictures objectForKey:route];if(old){cb(old);return;}
    NSMutableURLRequest *r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:[self.site stringByAppendingString:route]]];NSString *t=saved(self.site);
    if(t.length)[r setValue:[@"Bearer " stringByAppendingString:t] forHTTPHeaderField:@"Authorization"];
    NSUInteger epoch=self.epoch;[[self.session dataTaskWithRequest:r completionHandler:^(NSData*b,NSURLResponse*res,NSError*e){if(epoch!=self.epoch)return;
        if(e||[(NSHTTPURLResponse*)res statusCode]!=200||![res.MIMEType.lowercaseString isEqualToString:@"image/jpeg"]||b.length>3*1024*1024){cb(nil);return;}
        UIImage *img=[UIImage imageWithData:b];if(img)[self.pictures setObject:img forKey:route cost:b.length];cb(img);
    }]resume];}
@end

static void msg(UIViewController *vc,NSString*t,NSString*m){UIAlertController*a=[UIAlertController alertControllerWithTitle:t message:m preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];[vc presentViewController:a animated:YES completion:nil];}
static NSString *person(NSDictionary *d){return [NSString stringWithFormat:@"%@%@%@",S(d[@"name"]),I(d[@"is_blue"])?@" · 已认证":@"",S(d[@"handle"]).length?[@"  @" stringByAppendingString:S(d[@"handle"])]:@""];}
@interface SSCompose:UIViewController
@property NSInteger parentID;@property(strong)UITextView *text;@property BOOL sending;
@end
@implementation SSCompose
-(void)viewDidLoad{[super viewDidLoad];self.title=self.parentID?@"写回复":@"发布动态";self.view.backgroundColor=[UIColor systemBackgroundColor];
    UITextView *t=[[UITextView alloc]initWithFrame:CGRectZero];self.text=t;t.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];t.adjustsFontForContentSizeCategory=YES;
    t.accessibilityLabel=@"动态正文，最多五百字";t.translatesAutoresizingMaskIntoConstraints=NO;[self.view addSubview:t];
    UILayoutGuide *g=self.view.safeAreaLayoutGuide;for (NSLayoutConstraint *c in @[[t.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:14],[t.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-14],[t.topAnchor constraintEqualToAnchor:g.topAnchor constant:10],[t.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor constant:-6]]) c.active=YES;
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc]initWithTitle:@"发布" style:UIBarButtonItemStyleDone target:self action:@selector(submit)];[t becomeFirstResponder];}
-(void)submit{if(self.sending)return;NSString *body=[self.text.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];if(!body.length){msg(self,@"尚无内容",@"输入文字后再发布。");return;}
    NSMutableDictionary *p=[@{@"action":@"post",@"body":body}mutableCopy];if(self.parentID)p[@"parent_id"]=@(self.parentID);self.sending=YES;self.navigationItem.rightBarButtonItem.enabled=NO;
    [[SSAPI shared]call:@"action" params:nil body:p done:^(NSDictionary*d,NSString*e){self.sending=NO;self.navigationItem.rightBarButtonItem.enabled=YES;if(e)msg(self,@"未发布",e);else [self.navigationController popViewControllerAnimated:YES];}];}
@end

@interface SSScreen:UITableViewController
@property(copy)NSString *kind,*term;
@property NSInteger resourceID,pg;@property NSUInteger seq;@property BOOL busy,more;
@property(copy)NSArray *rows;@property(copy)NSDictionary *user;
+(instancetype)kind:(NSString*)k title:(NSString*)name ident:(NSInteger)i;
@end
@implementation SSScreen
+(instancetype)kind:(NSString*)k title:(NSString*)name ident:(NSInteger)i{SSScreen*x=[[self alloc]initWithStyle:UITableViewStyleInsetGrouped];x.kind=k;x.title=name;x.resourceID=i;x.term=@"";return x;}
-(void)viewDidLoad{[super viewDidLoad];self.tableView.rowHeight=UITableViewAutomaticDimension;self.tableView.estimatedRowHeight=82;
    UIRefreshControl*c=[[UIRefreshControl alloc]init];[c addTarget:self action:@selector(refresh) forControlEvents:UIControlEventValueChanged];self.refreshControl=c;
    if([self.kind isEqual:@"feed"]){self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc]initWithBarButtonSystemItem:UIBarButtonSystemItemCompose target:self action:@selector(compose)];self.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc]initWithTitle:@"正在关注" style:UIBarButtonItemStylePlain target:self action:@selector(following)];}
    if([self.kind isEqual:@"discover"])self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc]initWithBarButtonSystemItem:UIBarButtonSystemItemSearch target:self action:@selector(search)];}
-(void)viewWillAppear:(BOOL)animated{[super viewWillAppear:animated];[self refresh];}
-(NSDictionary*)row:(NSString*)k title:(NSString*)t sub:(NSString*)s data:(NSDictionary*)d{return @{@"k":k,@"t":t?:@"",@"s":s?:@"",@"d":d?:[NSDictionary dictionary]};}
-(void)replace:(NSArray*)r{self.rows=r;[self.tableView reloadData];}
-(void)account:(NSDictionary*)u error:(NSString*)error{
    NSMutableArray*r=[NSMutableArray array];SSAPI*a=[SSAPI shared];BOOL auth=saved(a.site).length>0;
    [r addObject:[self row:@"server" title:@"站点设置" sub:a.site.length?a.site:@"尚未连接 · 输入自己的 HTTPS 站点" data:nil]];
    if(error)[r addObject:[self row:@"refresh" title:@"未能读取账号，点此重试" sub:error data:nil]];
    if(!auth){[r addObject:[self row:@"login" title:@"登录本站账号" sub:@"密码只在本次 HTTPS 登录中使用；令牌保存在设备钥匙串。" data:nil]];}
    else{if(u){[r addObject:[self row:@"user" title:person(u) sub:S(u[@"email"]) data:u]];
            [r addObject:[self row:@"membership" title:I(u[@"is_member"])?@"已开通本站会员":@"普通账号" sub:[NSString stringWithFormat:@"邮箱%@ · 本站身份%@",I(u[@"verified"])?@"已验证":@"待验证",I(u[@"is_blue"])?@"已认证":@"未认证"] data:u]];}
        [r addObject:[self row:@"bookmarks" title:@"我的收藏" sub:@"只有当前账号可见" data:nil]];
        [r addObject:[self row:@"following" title:@"关注时间线" sub:@"查看已关注成员的动态" data:nil]];
        [r addObject:[self row:@"logout" title:@"退出登录" sub:@"撤销本站会话并移除本机钥匙串令牌" data:nil]];}
    [self replace:r];}
-(void)refresh{[self loadPage:1];}
-(void)loadPage:(NSInteger)p{
    NSUInteger seq=++self.seq;SSAPI*api=[SSAPI shared];self.busy=YES;void (^stop)(void)=^{self.busy=NO;[self.refreshControl endRefreshing];};
    if(!api.site.length){stop();if([self.kind isEqual:@"account"])[self account:nil error:NULL];else [self replace:@[[self row:@"server" title:@"连接你的社区" sub:@"设置支持移动 API 的 HTTPS 站点后，就能浏览和参与讨论。" data:nil]]];return;}
    if([self.kind isEqual:@"account"]){if(!saved(api.site).length){stop();[self account:nil error:NULL];return;}
        [api call:@"me" params:nil body:nil done:^(NSDictionary*d,NSString*e){if(seq!=self.seq)return;stop();[self account:d?D(d[@"user"]):nil error:e];}];return;}
    if([self.kind isEqual:@"membership"]){
        [api call:@"account" params:nil body:nil done:^(NSDictionary*d,NSString*e){if(seq!=self.seq)return;stop();
            if(e){[self replace:@[[self row:@"refresh" title:@"暂时无法获取本人订单" sub:e data:nil]]];return;}
            NSDictionary*u=D(d[@"user"]);NSMutableArray*r=[NSMutableArray arrayWithObject:[self row:@"info" title:I(u[@"is_member"])?@"本站会员已开通":@"普通账号" sub:[NSString stringWithFormat:@"邮箱%@ · 蓝V%@。交易摘要只读，应用不处理收款。",I(u[@"verified"])?@"已验证":@"待验证",I(u[@"is_blue"])?@"已认证":@"未认证"] data:nil]];
            for(NSDictionary*o in A(d[@"orders"])){NSString*amount=[o[@"amount"] description]?:@"";
                [r addObject:[self row:@"info" title:[NSString stringWithFormat:@"%@ · %@",S(o[@"status_label"]),amount] sub:[NSString stringWithFormat:@"%@\n%@ · %@",S(o[@"code"]),S(o[@"channel_label"]),when(o[@"created_at"])] data:nil]];}
            if(!A(d[@"orders"]).count)[r addObject:[self row:@"info" title:@"暂无本人订单" sub:@"本站账号没有可展示的购买记录。" data:nil]];[self replace:r];
        }];return;}
    if(([self.kind isEqual:@"following"]||[self.kind isEqual:@"bookmarks"]||[self.kind isEqual:@"notifications"])&&!saved(api.site).length){
        stop();[self replace:@[[self row:@"login" title:@"登录后查看" sub:@"使用当前站点的账号继续。" data:nil]]];return;}
    NSMutableDictionary*q=[@{@"pg":@(p)}mutableCopy];if(self.resourceID)q[@"id"]=@(self.resourceID);if(self.term.length)q[@"q"]=self.term;
    [api call:self.kind params:q body:nil done:^(NSDictionary*d,NSString*e){
        if(seq!=self.seq)return;stop();if(e){if(p==1)[self replace:@[[self row:@"refresh" title:@"暂时无法读取，点此重试" sub:e data:nil]]];else msg(self,@"未能加载下一页",e);return;}
        NSMutableArray*r=[NSMutableArray array];if(p>1){for(NSDictionary*old in self.rows)if(![S(old[@"k"])isEqual:@"next"])[r addObject:old];}
        if(p==1&&[self.kind isEqual:@"profile"]){NSDictionary*user=D(d[@"profile"]);self.user=user;[r addObject:[self row:@"profileMenu" title:person(user) sub:[NSString stringWithFormat:@"%@\n%ld 位关注者 · 点此查看用户操作",S(user[@"bio"]),(long)I(user[@"followers"])] data:user]];}
        if(p==1&&[self.kind isEqual:@"thread"]){NSDictionary*x=D(d[@"subject"]);if(I(x[@"id"])){
            [r addObject:[self row:@"user" title:person(x) sub:@"查看作者资料" data:x]];
            [r addObject:[self row:@"postMenu" title:S(x[@"body"]) sub:[NSString stringWithFormat:@"%ld 个喜欢 · %ld 条回复 · 点此互动",(long)I(x[@"likes"]),(long)I(x[@"replies"])] data:x]];
            if(S(x[@"photo_url"]).length)[r addObject:[self row:@"photo" title:@"查看动态配图" sub:@"从当前站点安全加载" data:x]];}}
        if(p==1&&[self.kind isEqual:@"discover"]){for(NSDictionary*u in A(d[@"people"]))[r addObject:[self row:@"user" title:person(u) sub:S(u[@"bio"]) data:u]];}
        for(NSDictionary*x in A(d[@"posts"])){[r addObject:[self row:@"thread" title:person(x) sub:[NSString stringWithFormat:@"%@%@\n%@ · %ld 个喜欢 · %ld 条回复",S(x[@"body"]),S(x[@"photo_url"]).length?@" · 含图":@"",S(x[@"created_at"]),(long)I(x[@"likes"]),(long)I(x[@"replies"])] data:x]];}
        if([self.kind isEqual:@"notifications"]){if(p==1&&A(d[@"notices"]).count)[r addObject:[self row:@"read" title:@"标记通知为已读" sub:@"" data:nil]];
            NSDictionary*labels=@{@"follow":@"关注了你",@"like":@"喜欢了你的动态",@"repost":@"转发了你的动态",@"reply":@"回复了你"};
            for(NSDictionary*n in A(d[@"notices"])){[r addObject:[self row:@"notice" title:[NSString stringWithFormat:@"%@ %@",S(n[@"name"]),labels[S(n[@"kind"])]?:@"与你互动"] sub:[NSString stringWithFormat:@"%@ · %@",I(n[@"is_read"])?@"已读":@"未读",S(n[@"created_at"])] data:n]];}}
        self.pg=p;self.more=I(d[@"has_more"])!=0;if(self.more)[r addObject:[self row:@"next" title:@"加载下一页" sub:@"" data:nil]];
        if(!r.count)[r addObject:[self row:@"refresh" title:@"这里还没有内容" sub:@"下拉刷新，或换个关键词再试。" data:nil]];[self replace:r];
    }];}
-(NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section{return self.rows.count;}
-(UITableViewCell*)tableView:(UITableView*)tv cellForRowAtIndexPath:(NSIndexPath*)ix{
    UITableViewCell*c=[tv dequeueReusableCellWithIdentifier:@"item"];if(!c)c=[[UITableViewCell alloc]initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"item"];
    NSDictionary*r=self.rows[ix.row];NSDictionary*d=D(r[@"d"]);c.textLabel.text=S(r[@"t"]);c.detailTextLabel.text=S(r[@"s"]);
    c.textLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];c.detailTextLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];c.detailTextLabel.textColor=[UIColor secondaryLabelColor];
    c.textLabel.numberOfLines=0;c.detailTextLabel.numberOfLines=[S(r[@"k"])isEqual:@"thread"]?5:0;c.textLabel.adjustsFontForContentSizeCategory=YES;c.detailTextLabel.adjustsFontForContentSizeCategory=YES;c.accessoryType=[S(r[@"k"])isEqual:@"info"]?0:UITableViewCellAccessoryDisclosureIndicator;
    NSString*photo=S(d[@"avatar_url"]);c.accessibilityIdentifier=photo;c.imageView.image=photo.length?[UIImage systemImageNamed:@"person.crop.circle"]:nil;
    if(photo.length){__weak UITableViewCell*w=c;[[SSAPI shared] image:photo done:^(UIImage*image){if(!image||![w.accessibilityIdentifier isEqual:photo])return;
        UIGraphicsImageRenderer*renderer=[[UIGraphicsImageRenderer alloc]initWithSize:CGSizeMake(34,34)];UIImage*thumb=[renderer imageWithActions:^(UIGraphicsImageRendererContext*ctx){[[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0,0,34,34)] addClip];[image drawInRect:CGRectMake(0,0,34,34)];}];w.imageView.image=thumb;[w setNeedsLayout];}];}return c;}
-(void)go:(NSString*)k title:(NSString*)t ident:(NSInteger)i{[self.navigationController pushViewController:[SSScreen kind:k title:t ident:i] animated:YES];}
-(void)following{[self go:@"following" title:@"正在关注" ident:0];}
-(void)compose{[self write:0];}
-(void)write:(NSInteger)i{if(!saved([SSAPI shared].site).length){[self login];return;}SSCompose*c=[SSCompose new];c.parentID=i;[self.navigationController pushViewController:c animated:YES];}
-(void)search{UIAlertController*a=[UIAlertController alertControllerWithTitle:@"搜索社区" message:@"搜索成员、动态或 #话题" preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField*f){f.text=self.term;f.placeholder=@"关键词";}];[a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"搜索" style:UIAlertActionStyleDefault handler:^(UIAlertAction*x){self.term=S(a.textFields.firstObject.text);[self refresh];}]];[self presentViewController:a animated:YES completion:nil];}
-(void)server{UIAlertController*a=[UIAlertController alertControllerWithTitle:@"连接站点" message:@"只连接你信任的 HTTPS 服务。切换成功会移除本机原站会话；原密码和令牌不会发送给新站点。" preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField*f){f.placeholder=@"https://community.example.org";f.text=[SSAPI shared].site.length?[SSAPI shared].site:S([[NSBundle mainBundle] objectForInfoDictionaryKey:@"ShoreDefaultSite"]);f.keyboardType=UIKeyboardTypeURL;f.autocapitalizationType=UITextAutocapitalizationTypeNone;f.autocorrectionType=UITextAutocorrectionTypeNo;}];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"验证并连接" style:UIAlertActionStyleDefault handler:^(UIAlertAction*x){[[SSAPI shared]switchSite:a.textFields.firstObject.text done:^(NSDictionary*d,NSString*e){if(e)msg(self,@"未连接",e);else{for(UINavigationController*nav in self.tabBarController.viewControllers)[nav popToRootViewControllerAnimated:NO];[self refresh];}}];}]];[self presentViewController:a animated:YES completion:nil];}
-(void)login{SSAPI*api=[SSAPI shared];if(!api.site.length){[self server];return;}UIAlertController*a=[UIAlertController alertControllerWithTitle:@"登录本站账号" message:api.site preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField*f){f.placeholder=@"电子邮箱";f.keyboardType=UIKeyboardTypeEmailAddress;f.autocapitalizationType=UITextAutocapitalizationTypeNone;f.autocorrectionType=UITextAutocorrectionTypeNo;}];
    [a addTextFieldWithConfigurationHandler:^(UITextField*f){f.placeholder=@"密码";f.secureTextEntry=YES;}];[a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"登录" style:UIAlertActionStyleDefault handler:^(UIAlertAction*x){NSString*email=S(a.textFields[0].text);NSString*pass=S(a.textFields[1].text);a.textFields[1].text=@"";
        [api call:@"login" params:nil body:@{@"email":email,@"password":pass,@"device":@"频岸 iOS"} done:^(NSDictionary*d,NSString*e){if(e)msg(self,@"登录失败",e);else [self refresh];}];}]];[self presentViewController:a animated:YES completion:nil];}
-(void)act:(NSString*)name ident:(NSInteger)i extra:(NSDictionary*)extra{
    if(!saved([SSAPI shared].site).length){[self login];return;}NSMutableDictionary*p=[@{@"action":name}mutableCopy];if(i)p[@"id"]=@(i);[p addEntriesFromDictionary:extra?:[NSDictionary dictionary]];
    [[SSAPI shared]call:@"action" params:nil body:p done:^(NSDictionary*d,NSString*e){if(e){msg(self,@"操作未完成",e);return;}if([name isEqual:@"block"]){[[SSAPI shared].pictures removeAllObjects];[self.navigationController popToRootViewControllerAnimated:YES];}else [self refresh];}];}
-(void)menu:(NSDictionary*)d member:(BOOL)member{
    NSInteger i=I(d[@"id"]);UIAlertController*a=[UIAlertController alertControllerWithTitle:member?S(d[@"name"]):@"动态操作" message:nil preferredStyle:UIAlertControllerStyleAlert];
    if(member){[a addAction:[UIAlertAction actionWithTitle:I(d[@"following"])?@"取消关注":@"关注" style:UIAlertActionStyleDefault handler:^(UIAlertAction*x){[self act:@"follow" ident:i extra:nil];}]];
        [a addAction:[UIAlertAction actionWithTitle:@"屏蔽此人…" style:UIAlertActionStyleDestructive handler:^(UIAlertAction*x){UIAlertController*b=[UIAlertController alertControllerWithTitle:@"确认屏蔽？" message:@"双方关注会解除，之后将互不可见。可在站点的屏蔽管理中解除。" preferredStyle:UIAlertControllerStyleAlert];[b addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];[b addAction:[UIAlertAction actionWithTitle:@"确认屏蔽" style:UIAlertActionStyleDestructive handler:^(UIAlertAction*y){[self act:@"block" ident:i extra:nil];}]];[self presentViewController:b animated:YES completion:nil];}]];}
    else{NSArray*actions=@[@[@"like",I(d[@"liked"])?@"取消喜欢":@"喜欢"],@[@"bookmark",I(d[@"bookmarked"])?@"取消收藏":@"收藏"],@[@"repost",I(d[@"reposted"])?@"取消转发":@"转发"]];
        for(NSArray*pair in actions)[a addAction:[UIAlertAction actionWithTitle:pair[1] style:UIAlertActionStyleDefault handler:^(UIAlertAction*x){[self act:pair[0] ident:i extra:nil];}]];
        [a addAction:[UIAlertAction actionWithTitle:@"写回复" style:UIAlertActionStyleDefault handler:^(UIAlertAction*x){[self write:i];}]];
        [a addAction:[UIAlertAction actionWithTitle:@"举报…" style:UIAlertActionStyleDestructive handler:^(UIAlertAction*x){UIAlertController*b=[UIAlertController alertControllerWithTitle:@"举报动态" message:@"请简述原因，以便站务审阅。" preferredStyle:UIAlertControllerStyleAlert];[b addTextFieldWithConfigurationHandler:^(UITextField*f){f.placeholder=@"举报原因";}];[b addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];[b addAction:[UIAlertAction actionWithTitle:@"提交举报" style:UIAlertActionStyleDestructive handler:^(UIAlertAction*y){[self act:@"report_post" ident:i extra:@{@"reason":S(b.textFields.firstObject.text)}];}]];[self presentViewController:b animated:YES completion:nil];}]];}
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];[self presentViewController:a animated:YES completion:nil];}
-(void)tableView:(UITableView*)tv didSelectRowAtIndexPath:(NSIndexPath*)ix{
    [tv deselectRowAtIndexPath:ix animated:YES];NSDictionary*r=self.rows[ix.row],*d=D(r[@"d"]);NSString*k=S(r[@"k"]);
    if([k isEqual:@"server"])[self server];else if([k isEqual:@"login"])[self login];else if([k isEqual:@"refresh"])[self refresh];
    else if([k isEqual:@"next"] && !self.busy)[self loadPage:self.pg+1];
    else if([k isEqual:@"thread"])[self go:@"thread" title:@"讨论" ident:I(d[@"id"])];
    else if([k isEqual:@"user"])[self go:@"profile" title:@"个人主页" ident:I(d[@"user_id"])?:I(d[@"id"])];
    else if([k isEqual:@"notice"]){if(I(d[@"post_id"]))[self go:@"thread" title:@"讨论" ident:I(d[@"post_id"])];else [self go:@"profile" title:@"个人主页" ident:I(d[@"actor_id"])];}
    else if([k isEqual:@"postMenu"]||[k isEqual:@"profileMenu"])[self menu:d member:[k isEqual:@"profileMenu"]];
    else if([k isEqual:@"following"])[self following];else if([k isEqual:@"bookmarks"])[self go:@"bookmarks" title:@"我的收藏" ident:0];
    else if([k isEqual:@"read"])[self act:@"read_notifications" ident:0 extra:nil];
    else if([k isEqual:@"membership"])[self go:@"membership" title:@"会员与本人订单" ident:0];
    else if([k isEqual:@"photo"]){[[SSAPI shared]image:S(d[@"photo_url"]) done:^(UIImage*i){if(!i){msg(self,@"图片暂不可用",@"下拉刷新后重试。");return;}
        UIViewController*c=[UIViewController new];c.title=@"动态配图";c.view.backgroundColor=[UIColor systemBackgroundColor];UIImageView*v=[[UIImageView alloc]initWithImage:i];v.contentMode=UIViewContentModeScaleAspectFit;v.frame=c.view.bounds;v.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;[c.view addSubview:v];[self.navigationController pushViewController:c animated:YES];}];}
    else if([k isEqual:@"logout"]){SSAPI*api=[SSAPI shared];[api call:@"logout" params:nil body:[NSDictionary dictionary] done:^(NSDictionary*d,NSString*e){BOOL ok=[api logoutLocal];[self refresh];if(!ok)msg(self,@"设备钥匙串不可用",@"请解锁设备后再清除。");else if(e)msg(self,@"本机令牌已移除",@"网络不可用或服务器未确认撤销。如有需要，请在站点管理账号会话。");}];}
}
@end

@interface SSScene:NSObject <UIWindowSceneDelegate>
@property(strong,nonatomic)UIWindow *window;
@end
@implementation SSScene
-(void)scene:(UIScene*)scene willConnectToSession:(UISceneSession*)session options:(UISceneConnectionOptions*)opts{
    if(![scene isKindOfClass:[UIWindowScene class]])return;UIWindow*w=[[UIWindow alloc]initWithWindowScene:(UIWindowScene*)scene];self.window=w;
    UITabBarController*t=[UITabBarController new];NSMutableArray*navs=[NSMutableArray array];
    for(NSArray*c in @[@[@"feed",@"动态",@"waveform"],@[@"discover",@"发现",@"magnifyingglass"],@[@"notifications",@"通知",@"bell"],@[@"account",@"我的",@"person.crop.circle"]]){
        SSScreen*s=[SSScreen kind:c[0] title:c[1] ident:0];UINavigationController*n=[[UINavigationController alloc]initWithRootViewController:s];n.navigationBar.prefersLargeTitles=YES;
        n.tabBarItem=[[UITabBarItem alloc]initWithTitle:c[1] image:[UIImage systemImageNamed:c[2]] tag:navs.count];[navs addObject:n];}
    t.viewControllers=navs;w.tintColor=[UIColor systemIndigoColor];w.rootViewController=t;[w makeKeyAndVisible];}
@end
@interface SSApp:UIResponder <UIApplicationDelegate>@end
@implementation SSApp @end
int main(int argc,char*argv[]){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass([SSApp class]));}}
