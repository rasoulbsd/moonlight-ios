//
//  DeviceStatusView.m
//  Moonlight
//

#import "DeviceStatusView.h"
#import "../Utility/MLTheme.h"

#import <Network/Network.h>
#include <Limelight.h>

static NSString* const kModeKey = @"ml.status.mode";
static NSString* const kClockKey = @"ml.status.clock";
static NSString* const kBatteryKey = @"ml.status.battery";
static NSString* const kConnectionKey = @"ml.status.connection";
static NSString* const kDelayKey = @"ml.status.delay";
static NSString* const kXKey = @"ml.status.x";
static NSString* const kYKey = @"ml.status.y";

@implementation MLDeviceStatusView {
    UIVisualEffectView* _background;
    UIStackView* _left;
    UIStackView* _right;
    NSTimer* _timer;
    nw_path_monitor_t _monitor;
    NSString* _connectionSymbol;
    NSString* _connectionName;
    CGPoint _dragStart;
    BOOL _dragging;
}

#pragma mark Preferences

+ (BOOL)boolForKey:(NSString*)key {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    return [defaults objectForKey:key] == nil ? YES : [defaults boolForKey:key];
}

+ (MLDeviceStatusMode)preferredMode {
    NSInteger mode = [[NSUserDefaults standardUserDefaults] integerForKey:kModeKey];
    return mode > MLDeviceStatusModeOff && mode < MLDeviceStatusModeCount ? (MLDeviceStatusMode)mode : MLDeviceStatusModeOff;
}
+ (void)setPreferredMode:(MLDeviceStatusMode)mode { [[NSUserDefaults standardUserDefaults] setInteger:mode forKey:kModeKey]; }
+ (BOOL)showsClock { return [self boolForKey:kClockKey]; }
+ (void)setShowsClock:(BOOL)value { [[NSUserDefaults standardUserDefaults] setBool:value forKey:kClockKey]; }
+ (BOOL)showsBattery { return [self boolForKey:kBatteryKey]; }
+ (void)setShowsBattery:(BOOL)value { [[NSUserDefaults standardUserDefaults] setBool:value forKey:kBatteryKey]; }
+ (BOOL)showsConnection { return [self boolForKey:kConnectionKey]; }
+ (void)setShowsConnection:(BOOL)value { [[NSUserDefaults standardUserDefaults] setBool:value forKey:kConnectionKey]; }
+ (BOOL)showsDelay { return [self boolForKey:kDelayKey]; }
+ (void)setShowsDelay:(BOOL)value { [[NSUserDefaults standardUserDefaults] setBool:value forKey:kDelayKey]; }

+ (NSString*)nameForMode:(MLDeviceStatusMode)mode {
    switch (mode) {
        case MLDeviceStatusModePinned: return @"Pinned at the top";
        case MLDeviceStatusModeFloating: return @"Floating";
        default: return @"Off";
    }
}

+ (CGFloat)pinnedHeight { return 24; }

#pragma mark View

- (instancetype)initWithMode:(MLDeviceStatusMode)mode {
    self = [super initWithFrame:CGRectZero];
    _mode = mode;
    BOOL floating = mode == MLDeviceStatusModeFloating;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    // The strip lets everything through. The pill takes touches, to be dragged.
    self.userInteractionEnabled = floating;
    self.isAccessibilityElement = YES;

    _background = [[UIVisualEffectView alloc] initWithEffect:floating ? [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark] : nil];
    _background.backgroundColor = floating ? nil : [UIColor blackColor];
    [self addSubview:_background];

    _left = [self makeRow];
    _right = [self makeRow];
    if (floating) {
        _background.layer.cornerCurve = kCACornerCurveContinuous;
        _background.layer.borderWidth = 1;
        _background.layer.borderColor = MLBorderColor().CGColor;
        _background.clipsToBounds = YES;
        _dragRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
        _dragRecognizer.maximumNumberOfTouches = 1;
        [self addGestureRecognizer:_dragRecognizer];
    }

    _connectionSymbol = @"wifi.slash";
    _connectionName = @"No connection";
    return self;
}

- (UIStackView*)makeRow {
    UIStackView* row = [[UIStackView alloc] init];
    row.spacing = 12;
    row.alignment = UIStackViewAlignmentCenter;
    row.userInteractionEnabled = NO;
    [self addSubview:row];
    return row;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_timer invalidate];
    _timer = nil;
    if (_monitor != nil) {
        nw_path_monitor_cancel(_monitor);
        _monitor = nil;
    }
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [UIDevice currentDevice].batteryMonitoringEnabled = self.window != nil;
    if (self.window == nil) {
        return;
    }

    __weak typeof(self) weakSelf = self;
    _timer = [NSTimer scheduledTimerWithTimeInterval:2 repeats:YES block:^(NSTimer* timer) {
        [weakSelf refresh];
    }];
    _timer.tolerance = 0.5;
    for (NSNotificationName name in @[UIDeviceBatteryLevelDidChangeNotification, UIDeviceBatteryStateDidChangeNotification]) {
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh) name:name object:nil];
    }

    _monitor = nw_path_monitor_create();
    nw_path_monitor_set_queue(_monitor, dispatch_get_main_queue());
    nw_path_monitor_set_update_handler(_monitor, ^(nw_path_t path) {
        [weakSelf pathChanged:path];
    });
    nw_path_monitor_start(_monitor);
    [self refresh];
}

- (void)pathChanged:(nw_path_t)path {
    if (nw_path_get_status(path) != nw_path_status_satisfied) {
        _connectionSymbol = @"wifi.slash";
        _connectionName = @"No connection";
    }
    else if (nw_path_uses_interface_type(path, nw_interface_type_wifi)) {
        _connectionSymbol = @"wifi";
        _connectionName = @"Wi-Fi";
    }
    else if (nw_path_uses_interface_type(path, nw_interface_type_cellular)) {
        _connectionSymbol = @"antenna.radiowaves.left.and.right";
        _connectionName = @"Cellular";
    }
    else {
        _connectionSymbol = @"network";
        _connectionName = @"Cable";
    }
    [self refresh];
}

#pragma mark Content

- (UIView*)itemWithSymbol:(NSString*)symbol text:(NSString*)text color:(UIColor*)color {
    UIStackView* item = [[UIStackView alloc] init];
    item.spacing = 4;
    item.alignment = UIStackViewAlignmentCenter;
    if (symbol != nil) {
        UIImageSymbolConfiguration* config = [UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold];
        UIImageView* icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:config]];
        icon.tintColor = color;
        [item addArrangedSubview:icon];
    }
    if (text != nil) {
        UILabel* label = [[UILabel alloc] init];
        label.text = text;
        label.textColor = color;
        label.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightSemibold];
        [item addArrangedSubview:label];
    }
    return item;
}

- (void)refresh {
    for (UIStackView* row in @[_left, _right]) {
        for (UIView* view in row.arrangedSubviews) {
            [view removeFromSuperview];
        }
    }
    BOOL floating = _mode == MLDeviceStatusModeFloating;
    // The pill has one row
    UIStackView* right = floating ? _left : _right;
    NSMutableArray<NSString*>* spoken = [NSMutableArray array];

    if (MLDeviceStatusView.showsClock) {
        NSDate* now = [NSDate date];
        NSString* time = [NSDateFormatter localizedStringFromDate:now dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle];
        [_left addArrangedSubview:[self itemWithSymbol:nil text:time color:MLTextColor()]];
        [spoken addObject:time];
        if (!floating) {
            NSString* day = [NSDateFormatter dateFormatFromTemplate:@"EEEMMMd" options:0 locale:[NSLocale currentLocale]];
            NSDateFormatter* formatter = [[NSDateFormatter alloc] init];
            formatter.dateFormat = day;
            [_left addArrangedSubview:[self itemWithSymbol:nil text:[formatter stringFromDate:now] color:MLMutedTextColor()]];
        }
    }
    uint32_t delay = 0, variance = 0;
    if (MLDeviceStatusView.showsDelay && LiGetEstimatedRttInfo(&delay, &variance)) {
        // Where typing and the pointer start to feel slow, and where they clearly do
        UIColor* color = delay < 40 ? MLTextColor() : delay < 90 ? MLWarningColor() : MLErrorColor();
        NSString* text = [NSString stringWithFormat:@"%u ms", delay];
        [right addArrangedSubview:[self itemWithSymbol:@"timer" text:text color:color]];
        [spoken addObject:[@"Delay " stringByAppendingString:text]];
    }
    if (MLDeviceStatusView.showsConnection) {
        BOOL connected = ![_connectionSymbol isEqualToString:@"wifi.slash"];
        [right addArrangedSubview:[self itemWithSymbol:_connectionSymbol text:nil color:connected ? MLTextColor() : MLErrorColor()]];
        [spoken addObject:_connectionName];
    }
    float level = [UIDevice currentDevice].batteryLevel;
    if (MLDeviceStatusView.showsBattery && level >= 0) {
        long percent = lroundf(level * 100);
        UIDeviceBatteryState state = [UIDevice currentDevice].batteryState;
        BOOL charging = state == UIDeviceBatteryStateCharging || state == UIDeviceBatteryStateFull;
        NSString* symbol = charging ? @"battery.100percent.bolt" : percent > 87 ? @"battery.100percent" : percent > 62 ? @"battery.75percent" :
            percent > 37 ? @"battery.50percent" : percent > 12 ? @"battery.25percent" : @"battery.0percent";
        UIColor* color = charging ? MLOnlineColor() : percent <= 20 ? MLErrorColor() : MLTextColor();
        [right addArrangedSubview:[self itemWithSymbol:symbol text:[NSString stringWithFormat:@"%ld%%", percent] color:color]];
        [spoken addObject:[NSString stringWithFormat:@"Battery %ld percent%@", percent, charging ? @", charging" : @""]];
    }
    self.hidden = _left.arrangedSubviews.count + _right.arrangedSubviews.count == 0;
    self.accessibilityLabel = [spoken componentsJoinedByString:@", "];
    [self layout];
}

#pragma mark Position

- (void)layout {
    UIView* parent = self.superview;
    if (parent == nil || _dragging) {
        return;
    }
    UIEdgeInsets safe = parent.safeAreaInsets;
    CGSize leftSize = [_left systemLayoutSizeFittingSize:UILayoutFittingCompressedSize];
    CGSize rightSize = [_right systemLayoutSizeFittingSize:UILayoutFittingCompressedSize];
    if (_mode == MLDeviceStatusModePinned) {
        CGFloat height = [MLDeviceStatusView pinnedHeight];
        self.frame = CGRectMake(0, 0, parent.bounds.size.width, safe.top + height);
        CGFloat margin = 16;
        _left.frame = CGRectMake(MAX(safe.left, margin), safe.top, leftSize.width, height);
        _right.frame = CGRectMake(self.bounds.size.width - MAX(safe.right, margin) - rightSize.width, safe.top, rightSize.width, height);
    }
    else {
        self.bounds = CGRectMake(0, 0, leftSize.width + 28, 32);
        _left.frame = CGRectMake(14, 0, leftSize.width, 32);
        _background.layer.cornerRadius = 16;
        NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
        BOOL moved = [defaults objectForKey:kXKey] != nil;
        CGRect area = [self centerArea];
        CGFloat x = moved ? [defaults doubleForKey:kXKey] : 0.5, y = moved ? [defaults doubleForKey:kYKey] : 0;
        self.center = CGPointMake(CGRectGetMinX(area) + MAX(0, MIN(1, x)) * area.size.width, CGRectGetMinY(area) + MAX(0, MIN(1, y)) * area.size.height);
    }
    _background.frame = self.bounds;
}

// Where the pill's center may be
- (CGRect)centerArea {
    CGRect area = UIEdgeInsetsInsetRect(self.superview.bounds, self.superview.safeAreaInsets);
    area = CGRectInset(area, self.bounds.size.width / 2 + 8, self.bounds.size.height / 2 + 8);
    return CGRectIsNull(area) ? CGRectZero : area;
}

- (void)dragged:(UIPanGestureRecognizer*)gesture {
    CGRect area = [self centerArea];
    switch (gesture.state) {
        case UIGestureRecognizerStateBegan:
            _dragging = YES;
            _dragStart = self.center;
            break;
        case UIGestureRecognizerStateChanged: {
            CGPoint move = [gesture translationInView:self.superview];
            self.center = CGPointMake(MAX(CGRectGetMinX(area), MIN(CGRectGetMaxX(area), _dragStart.x + move.x)),
                                      MAX(CGRectGetMinY(area), MIN(CGRectGetMaxY(area), _dragStart.y + move.y)));
            break;
        }
        default:
            if (_dragging) {
                _dragging = NO;
                NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
                [defaults setDouble:(self.center.x - CGRectGetMinX(area)) / MAX(1, area.size.width) forKey:kXKey];
                [defaults setDouble:(self.center.y - CGRectGetMinY(area)) / MAX(1, area.size.height) forKey:kYKey];
                MLHapticTap();
            }
            break;
    }
}

@end
