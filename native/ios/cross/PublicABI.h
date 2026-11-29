// Hand-authored signatures for the public APIs that Shore.m uses, not an Apple SDK.
// Only the local cross build uses this file; Xcode always imports Apple's SDK headers.
#pragma once
typedef signed long NSInteger; typedef unsigned long NSUInteger; typedef _Bool BOOL; typedef double CGFloat;
#define YES ((_Bool)1)
#define NO ((_Bool)0)
#define nil ((id)0)
#define NULL ((void*)0)
typedef struct{CGFloat x,y;}CGPoint;typedef struct{CGFloat width,height;}CGSize;typedef struct{CGPoint origin;CGSize size;}CGRect;
typedef struct{NSUInteger location,length;}NSRange;
static inline NSRange NSMakeRange(NSUInteger a,NSUInteger b){return(NSRange){a,b};}
static inline CGSize CGSizeMake(CGFloat a,CGFloat b){return(CGSize){a,b};}
static inline CGRect CGRectMake(CGFloat x,CGFloat y,CGFloat w,CGFloat h){return(CGRect){{x,y},{w,h}};}
#define CGRectZero ((CGRect){{0,0},{0,0}})
typedef unsigned short unichar;
@class NSString,NSArray,NSMutableArray,NSDictionary,NSMutableDictionary,NSURL,NSData,NSError,NSURLSession,NSURLSessionTask,NSURLResponse,NSURLRequest,NSURLCredentialStorage,NSHTTPCookieStorage,NSURLCache;
@protocol NSCopying @end
@protocol NSObject @end
typedef struct{unsigned long state; __unsafe_unretained id *itemsPtr;unsigned long *mutationsPtr;unsigned long extra[5];}NSFastEnumerationState;
@protocol NSFastEnumeration
-(NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState*)state objects:(id __unsafe_unretained *)buf count:(NSUInteger)len;
@end
@interface NSObject<NSObject>
+(instancetype)alloc;+(instancetype)new;-(instancetype)init;+(Class)class;-(BOOL)isKindOfClass:(Class)c;-(BOOL)isEqual:(id)x;-(NSString*)description;-(BOOL)respondsToSelector:(SEL)s;-(id)mutableCopy;
@end
@interface NSCharacterSet:NSObject
+(instancetype)whitespaceAndNewlineCharacterSet;
@end
@interface NSString:NSObject<NSCopying>
@property(readonly)NSUInteger length;@property(readonly)NSString*lowercaseString;
+(instancetype)stringWithFormat:(NSString*)format,...;
-(BOOL)isEqualToString:(NSString*)s;-(BOOL)containsString:(NSString*)s;-(NSString*)stringByAppendingString:(NSString*)s;-(NSString*)stringByTrimmingCharactersInSet:(NSCharacterSet*)s;
-(NSData*)dataUsingEncoding:(NSUInteger)enc;-(instancetype)initWithData:(NSData*)data encoding:(NSUInteger)enc;-(NSInteger)integerValue;
@end
@interface NSNumber:NSObject
+(NSNumber*)numberWithBool:(BOOL)n;+(NSNumber*)numberWithInteger:(NSInteger)n;+(NSNumber*)numberWithLong:(long)n;+(NSNumber*)numberWithInt:(int)n;-(NSInteger)integerValue;
@end
@interface NSArray<__covariant ObjectType>:NSObject<NSFastEnumeration>
+(instancetype)array;
@property(readonly)NSUInteger count;@property(readonly)ObjectType firstObject;
+(instancetype)arrayWithObjects:(const id __unsafe_unretained[])objects count:(NSUInteger)n;-(ObjectType)objectAtIndexedSubscript:(NSUInteger)i;
@end
@interface NSMutableArray<ObjectType>:NSArray<ObjectType>
+(instancetype)array;+(instancetype)arrayWithObject:(ObjectType)o;-(void)addObject:(ObjectType)o;
@end
@interface NSDictionary<KeyType,ObjectType>:NSObject<NSFastEnumeration>
+(instancetype)dictionary;
+(instancetype)dictionaryWithObjects:(const id __unsafe_unretained[])objs forKeys:(const id __unsafe_unretained[])keys count:(NSUInteger)n;
-(ObjectType)objectForKeyedSubscript:(KeyType)k;
@end
@interface NSMutableDictionary<KeyType,ObjectType>:NSDictionary<KeyType,ObjectType>
-(void)setObject:(ObjectType)o forKeyedSubscript:(KeyType)k;-(void)addEntriesFromDictionary:(NSDictionary*)d;
@end
@interface NSData:NSObject
@property(readonly)NSUInteger length;
@end
@interface NSBundle:NSObject
+(instancetype)mainBundle;-(id)objectForInfoDictionaryKey:(NSString*)key;
@end
@interface NSError:NSObject @end
@interface NSDate:NSObject
+(instancetype)dateWithTimeIntervalSince1970:(double)seconds;
@end
@interface NSDateFormatter:NSObject
+(NSString*)localizedStringFromDate:(NSDate*)d dateStyle:(NSUInteger)ds timeStyle:(NSUInteger)ts;
@end
enum{NSDateFormatterShortStyle=1,NSDateFormatterMediumStyle=2};
@interface NSCache:NSObject
@property NSUInteger totalCostLimit;
-(id)objectForKey:(id)k;-(void)setObject:(id)o forKey:(id)k cost:(NSUInteger)c;-(void)removeAllObjects;
@end
@interface NSOperationQueue:NSObject
+(instancetype)mainQueue;
@end
@interface NSUserDefaults:NSObject
+(instancetype)standardUserDefaults;-(NSString*)stringForKey:(NSString*)k;-(void)setObject:(id)o forKey:(NSString*)k;
@end
@interface NSRegularExpression:NSObject
+(instancetype)regularExpressionWithPattern:(NSString*)p options:(NSUInteger)o error:(NSError**)e;-(NSUInteger)numberOfMatchesInString:(NSString*)s options:(NSUInteger)o range:(NSRange)r;
@end
@interface NSURL:NSObject
@property(readonly)NSString *absoluteString;+(instancetype)URLWithString:(NSString*)s;
@end
@interface NSURLQueryItem:NSObject
+(instancetype)queryItemWithName:(NSString*)name value:(NSString*)v;
@end
@interface NSURLComponents:NSObject
@property(copy)NSString *scheme,*host,*path,*user,*password,*query,*fragment;@property(copy)NSArray*queryItems;@property(readonly)NSURL*URL;
+(instancetype)componentsWithString:(NSString*)s;
@end
@interface NSURLRequest:NSObject @end
@interface NSMutableURLRequest:NSURLRequest
+(instancetype)requestWithURL:(NSURL*)u;@property(copy)NSString*HTTPMethod;@property(copy)NSData*HTTPBody;-(void)setValue:(NSString*)s forHTTPHeaderField:(NSString*)h;
@end
@interface NSURLResponse:NSObject
@property(readonly)NSString*MIMEType;
@end
@interface NSHTTPURLResponse:NSURLResponse
@property(readonly)NSInteger statusCode;
@end
@interface NSURLSessionConfiguration:NSObject
+(instancetype)ephemeralSessionConfiguration;@property BOOL HTTPShouldSetCookies;@property(strong)NSHTTPCookieStorage *HTTPCookieStorage;@property(strong)NSURLCredentialStorage *URLCredentialStorage;@property(strong)NSURLCache *URLCache;@property double timeoutIntervalForRequest,timeoutIntervalForResource;
@end
@protocol NSURLSessionDelegate<NSObject>@end
@protocol NSURLSessionTaskDelegate<NSURLSessionDelegate>@end
@interface NSURLSessionTask:NSObject
-(void)resume;
@end
@interface NSURLSession:NSObject
+(instancetype)sessionWithConfiguration:(NSURLSessionConfiguration*)c delegate:(id<NSURLSessionDelegate>)d delegateQueue:(NSOperationQueue*)q;
-(void)invalidateAndCancel;-(NSURLSessionTask*)dataTaskWithRequest:(NSURLRequest*)r completionHandler:(void(^)(NSData*,NSURLResponse*,NSError*))cb;
@end
@interface NSJSONSerialization:NSObject
+(NSData*)dataWithJSONObject:(id)obj options:(NSUInteger)o error:(NSError**)e;+(id)JSONObjectWithData:(NSData*)d options:(NSUInteger)o error:(NSError**)e;
@end
@class UIColor,UIImage,UILabel,UIImageView,UIFont,NSLayoutXAxisAnchor,NSLayoutYAxisAnchor,NSLayoutConstraint,UILayoutGuide,UIBarButtonItem,UITabBarItem,UINavigationItem,UINavigationBar,UINavigationController,UITabBarController,UIViewController,UITextField,UIAlertAction,UIWindow,UIScene,UIWindowScene,UISceneSession,UISceneConnectionOptions,UIGraphicsImageRendererContext;
@interface NSIndexPath:NSObject
@property(readonly)NSInteger row;
@end
@interface UIColor:NSObject
+(UIColor*)systemBackgroundColor;+(UIColor*)secondaryLabelColor;+(UIColor*)systemIndigoColor;
@end
@interface UIFont:NSObject
+(UIFont*)preferredFontForTextStyle:(NSString*)s;
@end
@interface UIResponder:NSObject
-(BOOL)becomeFirstResponder;
@end
@interface UIView:UIResponder
@property CGRect frame,bounds;@property(strong)UIColor *backgroundColor,*tintColor;@property NSUInteger autoresizingMask;@property BOOL translatesAutoresizingMaskIntoConstraints;@property(copy)NSString *accessibilityLabel,*accessibilityIdentifier;
@property(readonly)UILayoutGuide *safeAreaLayoutGuide,*keyboardLayoutGuide;@property(readonly)NSLayoutXAxisAnchor *leadingAnchor,*trailingAnchor;@property(readonly)NSLayoutYAxisAnchor *topAnchor,*bottomAnchor;
@property NSInteger contentMode;-(instancetype)initWithFrame:(CGRect)frame;-(void)addSubview:(UIView*)v;-(void)setNeedsLayout;
@end
@interface UILayoutGuide:NSObject
@property(readonly)NSLayoutXAxisAnchor *leadingAnchor,*trailingAnchor;@property(readonly)NSLayoutYAxisAnchor *topAnchor,*bottomAnchor;
@end
@interface NSLayoutXAxisAnchor:NSObject
-(NSLayoutConstraint*)constraintEqualToAnchor:(NSLayoutXAxisAnchor*)a constant:(CGFloat)c;
@end
@interface NSLayoutYAxisAnchor:NSObject
-(NSLayoutConstraint*)constraintEqualToAnchor:(NSLayoutYAxisAnchor*)a constant:(CGFloat)c;
@end
@interface NSLayoutConstraint:NSObject
@property(getter=isActive) BOOL active;
@end
@interface UIImage:NSObject
+(UIImage*)imageWithData:(NSData*)data;+(UIImage*)systemImageNamed:(NSString*)s;-(void)drawInRect:(CGRect)r;
@end
@interface UIGraphicsImageRenderer:NSObject
-(instancetype)initWithSize:(CGSize)s;-(UIImage*)imageWithActions:(void(^)(UIGraphicsImageRendererContext*))block;
@end
@interface UIBezierPath:NSObject
+(instancetype)bezierPathWithOvalInRect:(CGRect)r;-(void)addClip;
@end
@interface UIImageView:UIView
@property(strong)UIImage*image;-(instancetype)initWithImage:(UIImage*)i;
@end
@interface UILabel:UIView
@property(copy)NSString *text;@property(strong)UIFont*font;@property NSInteger numberOfLines;@property(strong)UIColor*textColor;@property BOOL adjustsFontForContentSizeCategory;
@end
@interface UITextView:UIView
@property(copy)NSString*text;@property(strong)UIFont*font;@property BOOL adjustsFontForContentSizeCategory;
@end
@interface UITextField:UIView
@property(copy)NSString*placeholder,*text;@property NSInteger keyboardType,autocapitalizationType,autocorrectionType;@property BOOL secureTextEntry;
@end
@interface UIControl:UIView
-(void)addTarget:(id)t action:(SEL)a forControlEvents:(NSUInteger)e;
@end
@interface UIRefreshControl:UIControl
-(void)endRefreshing;
@end
@interface UINavigationItem:NSObject
@property(strong)UIBarButtonItem *leftBarButtonItem,*rightBarButtonItem;
@end
@interface UIBarButtonItem:NSObject
@property BOOL enabled;-(instancetype)initWithTitle:(NSString*)t style:(NSInteger)s target:(id)x action:(SEL)a;
-(instancetype)initWithBarButtonSystemItem:(NSInteger)s target:(id)x action:(SEL)a;
@end
@interface UINavigationBar:UIView
@property BOOL prefersLargeTitles;
@end
@interface UIViewController:UIResponder
@property(copy)NSString*title;@property(strong)UIView*view;@property(readonly)UINavigationItem*navigationItem;@property(readonly)UINavigationController*navigationController;@property(readonly)UITabBarController*tabBarController;@property(strong)UITabBarItem*tabBarItem;
-(void)viewDidLoad;-(void)viewWillAppear:(BOOL)a;-(void)presentViewController:(UIViewController*)vc animated:(BOOL)a completion:(void(^)(void))block;
@end
@interface UINavigationController:UIViewController
-(instancetype)initWithRootViewController:(UIViewController*)vc;@property(readonly)UINavigationBar*navigationBar;-(void)pushViewController:(UIViewController*)vc animated:(BOOL)a;
-(UIViewController*)popViewControllerAnimated:(BOOL)a;-(NSArray*)popToRootViewControllerAnimated:(BOOL)a;
@end
@interface UITabBarController:UIViewController
@property(copy)NSArray<UIViewController*>*viewControllers;
@end
@interface UITabBarItem:NSObject
-(instancetype)initWithTitle:(NSString*)t image:(UIImage*)i tag:(NSInteger)tag;
@end
@interface UITableViewCell:UIView
-(instancetype)initWithStyle:(NSInteger)s reuseIdentifier:(NSString*)i;
@property(readonly)UILabel *textLabel,*detailTextLabel;@property(readonly)UIImageView*imageView;@property NSInteger accessoryType;
@end
@interface UITableView:UIView
@property CGFloat rowHeight,estimatedRowHeight;-(UITableViewCell*)dequeueReusableCellWithIdentifier:(NSString*)s;-(void)reloadData;-(void)deselectRowAtIndexPath:(NSIndexPath*)i animated:(BOOL)a;
@end
@interface UITableViewController:UIViewController
-(instancetype)initWithStyle:(NSInteger)s;@property(strong)UITableView*tableView;@property(strong)UIRefreshControl*refreshControl;
@end
@interface UIAlertController:UIViewController
+(instancetype)alertControllerWithTitle:(NSString*)t message:(NSString*)m preferredStyle:(NSInteger)s;@property(readonly)NSArray<UITextField*>*textFields;
-(void)addTextFieldWithConfigurationHandler:(void(^)(UITextField*))cb;-(void)addAction:(UIAlertAction*)a;
@end
@interface UIAlertAction:NSObject
+(instancetype)actionWithTitle:(NSString*)t style:(NSInteger)s handler:(void(^)(UIAlertAction*))h;
@end
@protocol UIApplicationDelegate<NSObject>@end
@protocol UIWindowSceneDelegate<NSObject>@end
@interface UIScene:UIResponder @end
@interface UIWindowScene:UIScene @end
@interface UIWindow:UIView
-(instancetype)initWithWindowScene:(UIWindowScene*)scene;@property(strong)UIViewController*rootViewController;-(void)makeKeyAndVisible;
@end
typedef const struct __CFDictionary *CFDictionaryRef;typedef const void*CFTypeRef;
extern const void *const kSecClass,*const kSecClassGenericPassword,*const kSecAttrService,*const kSecAttrAccount,*const kSecReturnData,*const kSecMatchLimit,*const kSecMatchLimitOne,*const kSecValueData,*const kSecAttrAccessible,*const kSecAttrAccessibleWhenUnlockedThisDeviceOnly;
extern int SecItemAdd(CFDictionaryRef,CFTypeRef*),SecItemDelete(CFDictionaryRef),SecItemCopyMatching(CFDictionaryRef,CFTypeRef*);
extern NSString *NSStringFromClass(Class);
extern int UIApplicationMain(int,char*[],NSString*,NSString*);
extern NSString *const UIFontTextStyleBody,*const UIFontTextStyleHeadline,*const UIFontTextStyleSubheadline;
extern const CGFloat UITableViewAutomaticDimension;
enum{NSUTF8StringEncoding=4,UITableViewStyleInsetGrouped=2,UITableViewCellStyleSubtitle=3,UITableViewCellAccessoryDisclosureIndicator=1,
     UIControlEventValueChanged=1<<12,UIBarButtonItemStylePlain=0,UIBarButtonItemStyleDone=2,UIBarButtonSystemItemCompose=7,UIBarButtonSystemItemSearch=12,
     UIAlertControllerStyleAlert=1,UIAlertActionStyleDefault=0,UIAlertActionStyleCancel=1,UIAlertActionStyleDestructive=2,
     UIKeyboardTypeURL=3,UIKeyboardTypeEmailAddress=7,UITextAutocapitalizationTypeNone=0,UITextAutocorrectionTypeNo=1,
     UIViewAutoresizingFlexibleWidth=2,UIViewAutoresizingFlexibleHeight=16,UIViewContentModeScaleAspectFit=1};
