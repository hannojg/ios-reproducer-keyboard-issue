//
//  ViewController.m
//  iOSReproducer
//
//  Created by Hanno Goedecke on 23.04.26.
//

#import "ViewController.h"

@interface AutoFocusTextField : UITextField
@property (nonatomic, assign) BOOL shouldAutoFocusOnMoveToWindow;
@property (nonatomic, assign) BOOL shouldAutoFocusOnWillMoveToWindow;
@property (nonatomic, assign) NSTimeInterval moveToWindowAutoFocusDelay;
@property (nonatomic, copy) void (^logHandler)(NSString *message);
@end

@implementation AutoFocusTextField {
    BOOL _didMoveToWindowOnce;
    BOOL _willMoveToWindowOnce;
}

- (void)willMoveToWindow:(UIWindow *)newWindow {
    if (self.shouldAutoFocusOnWillMoveToWindow && !_willMoveToWindowOnce && newWindow != nil) {
        [self becomeFirstResponder];
    }

    _willMoveToWindowOnce = YES;
    [super willMoveToWindow:newWindow];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];

    if (self.shouldAutoFocusOnMoveToWindow && !_didMoveToWindowOnce) {
        __weak AutoFocusTextField *weakSelf = self;
        void (^focusBlock)(void) = ^{
            AutoFocusTextField *strongSelf = weakSelf;
            if (strongSelf == nil || strongSelf.window == nil) {
                return;
            }

            if (strongSelf.logHandler) {
                strongSelf.logHandler([NSString stringWithFormat:@"didMoveToWindow becomeFirstResponder delay=%.0fms",
                                       strongSelf.moveToWindowAutoFocusDelay * 1000.0]);
            }

            [strongSelf becomeFirstResponder];
        };

        if (self.moveToWindowAutoFocusDelay > 0) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(self.moveToWindowAutoFocusDelay * NSEC_PER_SEC)),
                           dispatch_get_main_queue(),
                           focusBlock);
        } else if (self.moveToWindowAutoFocusDelay == 0) {
            dispatch_async(dispatch_get_main_queue(), focusBlock);
        } else {
            if (self.logHandler) {
                self.logHandler(@"didMoveToWindow becomeFirstResponder immediate");
            }
            [self becomeFirstResponder];
        }
    }

    _didMoveToWindowOnce = YES;
}

@end

typedef NS_ENUM(NSInteger, FocusTiming) {
    FocusTimingDidMoveToWindow = 0,
    FocusTimingViewWillAppear = 1,
    FocusTimingViewIsAppearing = 2,
    FocusTimingViewDidAppear = 3,
    FocusTimingWillMoveToWindow = 4,
    FocusTimingDidMoveToWindowAsync = 5,
    FocusTimingDidMoveToWindowDelay16 = 6,
    FocusTimingDidMoveToWindowDelay32 = 7,
    FocusTimingDidMoveToWindowDelay48 = 8,
    FocusTimingNone = 9,
};

static NSString *FocusTimingDescription(FocusTiming focusTiming) {
    switch (focusTiming) {
        case FocusTimingDidMoveToWindow:
            return @"didMoveToWindow immediate";
        case FocusTimingViewWillAppear:
            return @"viewWillAppear";
        case FocusTimingViewIsAppearing:
            return @"viewIsAppearing";
        case FocusTimingViewDidAppear:
            return @"viewDidAppear";
        case FocusTimingWillMoveToWindow:
            return @"willMoveToWindow";
        case FocusTimingDidMoveToWindowAsync:
            return @"didMoveToWindow main.async";
        case FocusTimingDidMoveToWindowDelay16:
            return @"didMoveToWindow 16ms";
        case FocusTimingDidMoveToWindowDelay32:
            return @"didMoveToWindow 32ms";
        case FocusTimingDidMoveToWindowDelay48:
            return @"didMoveToWindow 48ms";
        case FocusTimingNone:
            return @"none";
    }
}

static NSTimeInterval DidMoveToWindowAutoFocusDelay(FocusTiming focusTiming) {
    switch (focusTiming) {
        case FocusTimingDidMoveToWindow:
            return -1.0;
        case FocusTimingDidMoveToWindowAsync:
            return 0.0;
        case FocusTimingDidMoveToWindowDelay16:
            return 0.016;
        case FocusTimingDidMoveToWindowDelay32:
            return 0.032;
        case FocusTimingDidMoveToWindowDelay48:
            return 0.048;
        case FocusTimingViewWillAppear:
        case FocusTimingViewIsAppearing:
        case FocusTimingViewDidAppear:
        case FocusTimingWillMoveToWindow:
        case FocusTimingNone:
            return -1.0;
    }
}

static BOOL FocusTimingUsesDidMoveToWindow(FocusTiming focusTiming) {
    return focusTiming == FocusTimingDidMoveToWindow ||
        focusTiming == FocusTimingDidMoveToWindowAsync ||
        focusTiming == FocusTimingDidMoveToWindowDelay16 ||
        focusTiming == FocusTimingDidMoveToWindowDelay32 ||
        focusTiming == FocusTimingDidMoveToWindowDelay48;
}

@class ScreenBViewController;

@interface ScreenAViewController : UIViewController
- (instancetype)initWithFocusTiming:(FocusTiming)focusTiming logHandler:(void (^)(NSString *message))logHandler;
@end

@interface ScreenBViewController : UIViewController
- (instancetype)initWithFocusTiming:(FocusTiming)focusTiming logHandler:(void (^)(NSString *message))logHandler;
@end

@interface ViewController () <UINavigationControllerDelegate>
@property (nonatomic, strong) UINavigationController *screensNavigationController;
@property (nonatomic, strong) UITextView *logView;
@property (nonatomic, strong) NSMutableArray<NSString *> *logLines;
@property (nonatomic, strong) CADisplayLink *displayLink;
@property (nonatomic, weak) UIViewController *transitionFromViewController;
@property (nonatomic, weak) UIViewController *transitionToViewController;
@property (nonatomic, assign) CGRect transitionFromStartFrame;
@property (nonatomic, assign) CGRect transitionToStartFrame;
@property (nonatomic, assign) NSTimeInterval transitionStartTime;
@property (nonatomic, strong) NSMutableArray<NSString *> *transitionSamples;

@end

@implementation ViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = [UIColor colorWithRed:250.0 / 255.0 green:255.0 / 255.0 blue:254.0 / 255.0 alpha:1.0];
    self.logLines = [NSMutableArray new];

    __weak ViewController *weakSelf = self;
    ScreenAViewController *screenA = [[ScreenAViewController alloc] initWithFocusTiming:FocusTimingDidMoveToWindow
                                                                             logHandler:^(NSString *message) {
        [weakSelf appendLog:message];
    }];

    self.screensNavigationController = [[UINavigationController alloc] initWithRootViewController:screenA];
    self.screensNavigationController.delegate = self;
    self.screensNavigationController.view.translatesAutoresizingMaskIntoConstraints = NO;

    [self addChildViewController:self.screensNavigationController];
    [self.view addSubview:self.screensNavigationController.view];
    [self.screensNavigationController didMoveToParentViewController:self];

    self.logView = [[UITextView alloc] initWithFrame:CGRectZero];
    self.logView.translatesAutoresizingMaskIntoConstraints = NO;
    self.logView.editable = NO;
    self.logView.selectable = YES;
    self.logView.font = [UIFont monospacedSystemFontOfSize:11.0 weight:UIFontWeightRegular];
    self.logView.textColor = UIColor.labelColor;
    self.logView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.82];
    self.logView.layer.borderWidth = 1.0;
    self.logView.layer.borderColor = UIColor.separatorColor.CGColor;
    [self.view addSubview:self.logView];

    UILayoutGuide *safeArea = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.screensNavigationController.view.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.screensNavigationController.view.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.screensNavigationController.view.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.screensNavigationController.view.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [self.logView.leadingAnchor constraintEqualToAnchor:safeArea.leadingAnchor constant:12.0],
        [self.logView.trailingAnchor constraintEqualToAnchor:safeArea.trailingAnchor constant:-12.0],
        [self.logView.bottomAnchor constraintEqualToAnchor:safeArea.bottomAnchor constant:-12.0],
        [self.logView.heightAnchor constraintEqualToConstant:120.0],
    ]];

    [self appendLog:@"Embedded UINavigationController installed"];
}

- (void)appendLog:(NSString *)message {
    NSString *line = [NSString stringWithFormat:@"%.3f %@", CACurrentMediaTime(), message];
    [self.logLines addObject:line];

    if (self.logLines.count > 80) {
        [self.logLines removeObjectsInRange:NSMakeRange(0, self.logLines.count - 80)];
    }

    self.logView.text = [self.logLines componentsJoinedByString:@"\n"];
    if (self.logView.text.length > 0) {
        [self.logView scrollRangeToVisible:NSMakeRange(self.logView.text.length - 1, 1)];
    }

    NSLog(@"%@", line);
}

- (void)navigationController:(UINavigationController *)navigationController
      willShowViewController:(UIViewController *)viewController
                    animated:(BOOL)animated {
    [self appendLog:[NSString stringWithFormat:@"willShow %@ animated=%@", viewController.title, animated ? @"YES" : @"NO"]];

    id<UIViewControllerTransitionCoordinator> coordinator = navigationController.transitionCoordinator;
    if (coordinator == nil) {
        return;
    }

    self.transitionFromViewController = [coordinator viewControllerForKey:UITransitionContextFromViewControllerKey];
    self.transitionToViewController = [coordinator viewControllerForKey:UITransitionContextToViewControllerKey];
    self.transitionFromStartFrame = self.transitionFromViewController.view.frame;
    self.transitionToStartFrame = self.transitionToViewController.view.frame;
    self.transitionStartTime = CACurrentMediaTime();
    self.transitionSamples = [NSMutableArray new];

    [self.displayLink invalidate];
    self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(sampleTransition)];
    [self.displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];

    __weak ViewController *weakSelf = self;
    [coordinator animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
        [weakSelf appendLog:[NSString stringWithFormat:@"transition completion callback invoked cancelled=%@ elapsed=%.0fms",
                             context.isCancelled ? @"YES" : @"NO",
                             (CACurrentMediaTime() - weakSelf.transitionStartTime) * 1000.0]];
        NSUInteger sampleCount = weakSelf.transitionSamples.count;
        NSUInteger startIndex = sampleCount > 12 ? sampleCount - 12 : 0;
        for (NSUInteger index = startIndex; index < sampleCount; index++) {
            [weakSelf appendLog:weakSelf.transitionSamples[index]];
        }
        [weakSelf.displayLink invalidate];
        weakSelf.displayLink = nil;
        weakSelf.transitionSamples = nil;
    }];
}

- (void)sampleTransition {
    CALayer *fromPresentationLayer = self.transitionFromViewController.view.layer.presentationLayer;
    CALayer *toPresentationLayer = self.transitionToViewController.view.layer.presentationLayer;
    CGRect fromFrame = fromPresentationLayer ? fromPresentationLayer.frame : self.transitionFromViewController.view.frame;
    CGRect toFrame = toPresentationLayer ? toPresentationLayer.frame : self.transitionToViewController.view.frame;
    NSTimeInterval elapsed = CACurrentMediaTime() - self.transitionStartTime;

    [self.transitionSamples addObject:[NSString stringWithFormat:@"sample %.0fms from.x=%.1f to.x=%.1f",
                                       elapsed * 1000.0,
                                       CGRectGetMinX(fromFrame),
                                       CGRectGetMinX(toFrame)]];
}


@end

@implementation ScreenAViewController {
    FocusTiming _focusTiming;
    void (^_logHandler)(NSString *message);
}

- (instancetype)initWithFocusTiming:(FocusTiming)focusTiming logHandler:(void (^)(NSString *message))logHandler {
    if (self = [super initWithNibName:nil bundle:nil]) {
        _focusTiming = focusTiming;
        _logHandler = [logHandler copy];
        self.title = @"ScreenA";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = [UIColor colorWithRed:250.0 / 255.0 green:255.0 / 255.0 blue:254.0 / 255.0 alpha:1.0];

    UIStackView *stackView = [[UIStackView alloc] initWithFrame:CGRectZero];
    stackView.translatesAutoresizingMaskIntoConstraints = NO;
    stackView.axis = UILayoutConstraintAxisVertical;
    stackView.alignment = UIStackViewAlignmentCenter;
    stackView.spacing = 14.0;
    [self.view addSubview:stackView];

    UIButton *matchingButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [matchingButton setTitle:@"Go to Screen B" forState:UIControlStateNormal];
    [matchingButton addTarget:self action:@selector(pushMatchingReproducer) forControlEvents:UIControlEventTouchUpInside];
    [stackView addArrangedSubview:matchingButton];

    UILabel *caption = [[UILabel alloc] initWithFrame:CGRectZero];
    caption.text = @"UITextField focuses in didMoveToWindow, matching React Native TextInput autoFocus.";
    caption.textAlignment = NSTextAlignmentCenter;
    caption.numberOfLines = 0;
    caption.font = [UIFont systemFontOfSize:14.0];
    caption.textColor = UIColor.secondaryLabelColor;
    [stackView addArrangedSubview:caption];

    UIButton *willMoveToWindowButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [willMoveToWindowButton setTitle:@"Compare: focus in willMoveToWindow" forState:UIControlStateNormal];
    [willMoveToWindowButton addTarget:self action:@selector(pushWillMoveToWindowVariant) forControlEvents:UIControlEventTouchUpInside];
    [stackView addArrangedSubview:willMoveToWindowButton];

    UIButton *didMoveToWindowAsyncButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [didMoveToWindowAsyncButton setTitle:@"Compare: didMoveToWindow + main.async" forState:UIControlStateNormal];
    [didMoveToWindowAsyncButton addTarget:self action:@selector(pushDidMoveToWindowAsyncVariant) forControlEvents:UIControlEventTouchUpInside];
    [stackView addArrangedSubview:didMoveToWindowAsyncButton];

    UIButton *didMoveToWindowDelay16Button = [UIButton buttonWithType:UIButtonTypeSystem];
    [didMoveToWindowDelay16Button setTitle:@"Compare: didMoveToWindow + 16ms" forState:UIControlStateNormal];
    [didMoveToWindowDelay16Button addTarget:self action:@selector(pushDidMoveToWindowDelay16Variant) forControlEvents:UIControlEventTouchUpInside];
    [stackView addArrangedSubview:didMoveToWindowDelay16Button];

    UIButton *didMoveToWindowDelay32Button = [UIButton buttonWithType:UIButtonTypeSystem];
    [didMoveToWindowDelay32Button setTitle:@"Compare: didMoveToWindow + 32ms" forState:UIControlStateNormal];
    [didMoveToWindowDelay32Button addTarget:self action:@selector(pushDidMoveToWindowDelay32Variant) forControlEvents:UIControlEventTouchUpInside];
    [stackView addArrangedSubview:didMoveToWindowDelay32Button];

    UIButton *didMoveToWindowDelay48Button = [UIButton buttonWithType:UIButtonTypeSystem];
    [didMoveToWindowDelay48Button setTitle:@"Compare: didMoveToWindow + 48ms" forState:UIControlStateNormal];
    [didMoveToWindowDelay48Button addTarget:self action:@selector(pushDidMoveToWindowDelay48Variant) forControlEvents:UIControlEventTouchUpInside];
    [stackView addArrangedSubview:didMoveToWindowDelay48Button];

    UIButton *viewDidAppearButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [viewDidAppearButton setTitle:@"Compare: focus in viewDidAppear" forState:UIControlStateNormal];
    [viewDidAppearButton addTarget:self action:@selector(pushViewDidAppearVariant) forControlEvents:UIControlEventTouchUpInside];
    [stackView addArrangedSubview:viewDidAppearButton];

    UIButton *viewIsAppearingButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [viewIsAppearingButton setTitle:@"Compare: focus in viewIsAppearing" forState:UIControlStateNormal];
    [viewIsAppearingButton addTarget:self action:@selector(pushViewIsAppearingVariant) forControlEvents:UIControlEventTouchUpInside];
    [stackView addArrangedSubview:viewIsAppearingButton];

    UIButton *viewWillAppearButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [viewWillAppearButton setTitle:@"Compare: focus in viewWillAppear" forState:UIControlStateNormal];
    [viewWillAppearButton addTarget:self action:@selector(pushViewWillAppearVariant) forControlEvents:UIControlEventTouchUpInside];
    [stackView addArrangedSubview:viewWillAppearButton];

    UIButton *noFocusButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [noFocusButton setTitle:@"Compare: no auto focus" forState:UIControlStateNormal];
    [noFocusButton addTarget:self action:@selector(pushNoFocusVariant) forControlEvents:UIControlEventTouchUpInside];
    [stackView addArrangedSubview:noFocusButton];

    UILayoutGuide *safeArea = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [stackView.centerXAnchor constraintEqualToAnchor:safeArea.centerXAnchor],
        [stackView.centerYAnchor constraintEqualToAnchor:safeArea.centerYAnchor constant:-50.0],
        [stackView.widthAnchor constraintLessThanOrEqualToAnchor:safeArea.widthAnchor constant:-40.0],
    ]];
}

- (void)pushMatchingReproducer {
    [self pushScreenBWithFocusTiming:_focusTiming];
}

- (void)pushWillMoveToWindowVariant {
    [self pushScreenBWithFocusTiming:FocusTimingWillMoveToWindow];
}

- (void)pushDidMoveToWindowAsyncVariant {
    [self pushScreenBWithFocusTiming:FocusTimingDidMoveToWindowAsync];
}

- (void)pushDidMoveToWindowDelay16Variant {
    [self pushScreenBWithFocusTiming:FocusTimingDidMoveToWindowDelay16];
}

- (void)pushDidMoveToWindowDelay32Variant {
    [self pushScreenBWithFocusTiming:FocusTimingDidMoveToWindowDelay32];
}

- (void)pushDidMoveToWindowDelay48Variant {
    [self pushScreenBWithFocusTiming:FocusTimingDidMoveToWindowDelay48];
}

- (void)pushViewDidAppearVariant {
    [self pushScreenBWithFocusTiming:FocusTimingViewDidAppear];
}

- (void)pushViewIsAppearingVariant {
    [self pushScreenBWithFocusTiming:FocusTimingViewIsAppearing];
}

- (void)pushViewWillAppearVariant {
    [self pushScreenBWithFocusTiming:FocusTimingViewWillAppear];
}

- (void)pushNoFocusVariant {
    [self pushScreenBWithFocusTiming:FocusTimingNone];
}

- (void)pushScreenBWithFocusTiming:(FocusTiming)focusTiming {
    if (_logHandler) {
        _logHandler([NSString stringWithFormat:@"push requested focusTiming=%@ (%ld)",
                     FocusTimingDescription(focusTiming),
                     (long)focusTiming]);
    }

    ScreenBViewController *screenB = [[ScreenBViewController alloc] initWithFocusTiming:focusTiming logHandler:_logHandler];
    [self.navigationController pushViewController:screenB animated:YES];
}

@end

@implementation ScreenBViewController {
    FocusTiming _focusTiming;
    AutoFocusTextField *_textField;
    void (^_logHandler)(NSString *message);
}

- (instancetype)initWithFocusTiming:(FocusTiming)focusTiming logHandler:(void (^)(NSString *message))logHandler {
    if (self = [super initWithNibName:nil bundle:nil]) {
        _focusTiming = focusTiming;
        _logHandler = [logHandler copy];
        self.title = @"ScreenB";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = [UIColor colorWithRed:250.0 / 255.0 green:255.0 / 255.0 blue:254.0 / 255.0 alpha:1.0];

    _textField = [[AutoFocusTextField alloc] initWithFrame:CGRectZero];
    _textField.translatesAutoresizingMaskIntoConstraints = NO;
    _textField.placeholder = @"Enter text";
    _textField.borderStyle = UITextBorderStyleRoundedRect;
    _textField.shouldAutoFocusOnMoveToWindow = FocusTimingUsesDidMoveToWindow(_focusTiming);
    _textField.moveToWindowAutoFocusDelay = DidMoveToWindowAutoFocusDelay(_focusTiming);
    _textField.shouldAutoFocusOnWillMoveToWindow = _focusTiming == FocusTimingWillMoveToWindow;
    _textField.logHandler = _logHandler;
    [_textField addTarget:self action:@selector(textFieldDidBeginEditing:) forControlEvents:UIControlEventEditingDidBegin];
    [self.view addSubview:_textField];

    UIButton *backButton = [UIButton buttonWithType:UIButtonTypeSystem];
    backButton.translatesAutoresizingMaskIntoConstraints = NO;
    [backButton setTitle:@"Go Back" forState:UIControlStateNormal];
    [backButton addTarget:self action:@selector(goBack) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:backButton];

    UILayoutGuide *safeArea = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_textField.topAnchor constraintEqualToAnchor:safeArea.topAnchor constant:20.0],
        [_textField.centerXAnchor constraintEqualToAnchor:safeArea.centerXAnchor],
        [_textField.widthAnchor constraintEqualToAnchor:safeArea.widthAnchor multiplier:0.8],
        [_textField.heightAnchor constraintEqualToConstant:40.0],

        [backButton.topAnchor constraintEqualToAnchor:_textField.bottomAnchor constant:16.0],
        [backButton.centerXAnchor constraintEqualToAnchor:safeArea.centerXAnchor],
    ]];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];

    if (_logHandler) {
        _logHandler([NSString stringWithFormat:@"ScreenB viewWillAppear animated=%@ focusTiming=%@",
                     animated ? @"YES" : @"NO",
                     FocusTimingDescription(_focusTiming)]);
    }

    if (_focusTiming == FocusTimingViewWillAppear) {
        if (_logHandler) {
            _logHandler(@"viewWillAppear becomeFirstResponder");
        }
        [_textField becomeFirstResponder];
    }
}

- (void)viewIsAppearing:(BOOL)animated {
    [super viewIsAppearing:animated];

    if (_logHandler) {
        _logHandler([NSString stringWithFormat:@"ScreenB viewIsAppearing animated=%@ focusTiming=%@",
                     animated ? @"YES" : @"NO",
                     FocusTimingDescription(_focusTiming)]);
    }

    if (_focusTiming == FocusTimingViewIsAppearing) {
        if (_logHandler) {
            _logHandler(@"viewIsAppearing becomeFirstResponder");
        }
        [_textField becomeFirstResponder];
    }
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];

    if (_logHandler) {
        _logHandler([NSString stringWithFormat:@"ScreenB viewDidAppear animated=%@ focusTiming=%@",
                     animated ? @"YES" : @"NO",
                     FocusTimingDescription(_focusTiming)]);
    }

    if (_focusTiming == FocusTimingViewDidAppear) {
        if (_logHandler) {
            _logHandler(@"viewDidAppear becomeFirstResponder");
        }
        [_textField becomeFirstResponder];
    }
}

- (void)textFieldDidBeginEditing:(UITextField *)textField {
    if (_logHandler) {
        _logHandler(@"textField didBeginEditing");
    }
}

- (void)goBack {
    [self.navigationController popViewControllerAnimated:YES];
}

@end
