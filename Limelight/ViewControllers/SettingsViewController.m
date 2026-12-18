//
//  SettingsViewController.m
//  Moonlight
//
//  Created by Diego Waxemberg on 10/27/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "../Utility/MLTheme.h"
#import "SettingsViewController.h"
#import <objc/runtime.h>
#import "RelativeTouchHandler.h"
#import "KeyboardSupport.h"
#import "StreamMenu.h"
#import "TemporarySettings.h"
#import "DataManager.h"
#import "Utils.h"

#import <VideoToolbox/VideoToolbox.h>
#import <AVFoundation/AVFoundation.h>

enum {
    RESOLUTION_TABLE_SIZE = 7,
    RESOLUTION_TABLE_SAFE_AREA_INDEX = 4,
    RESOLUTION_TABLE_FULL_INDEX = 5,
    RESOLUTION_TABLE_CUSTOM_INDEX = RESOLUTION_TABLE_SIZE - 1,
};


#pragma mark - Trackpad gesture settings

typedef void (^MLChoiceHandler)(NSInteger choice);

// A simple checkmark list for picking one option
@interface MLChoiceViewController : UITableViewController
- (instancetype)initWithTitle:(NSString*)title options:(NSArray<NSString*>*)options selected:(NSInteger)selected handler:(MLChoiceHandler)handler;
@end

@implementation MLChoiceViewController {
    NSArray<NSString*>* _options;
    NSInteger _selected;
    MLChoiceHandler _handler;
}

- (instancetype)initWithTitle:(NSString*)title options:(NSArray<NSString*>*)options selected:(NSInteger)selected handler:(MLChoiceHandler)handler {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    self.title = title;
    _options = options;
    _selected = selected;
    _handler = handler;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = MLBackgroundColor();
    self.tableView.tintColor = MLTintColor();
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _options.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:@"choice"];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"choice"];
    }
    UIListContentConfiguration* content = [cell defaultContentConfiguration];
    content.text = _options[indexPath.row];
    content.textProperties.color = MLTextColor();
    cell.contentConfiguration = content;
    cell.backgroundColor = MLCardColor();
    cell.accessoryType = indexPath.row == _selected ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    _selected = indexPath.row;
    MLHapticSelection();
    if (_handler) {
        _handler(_selected);
    }
    [self.navigationController popViewControllerAnimated:YES];
}

@end

// Explains Guided Access, the only thing that stops iPadOS from acting on its own
// shortcuts and trackpad swipes during a stream
@interface MLLockGuideViewController : UITableViewController
@end

@implementation MLLockGuideViewController {
    NSArray<NSDictionary*>* _sections;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    self.title = @"Full iPad Lock";
    _sections = @[
        @{ @"title": @"Set up once",
           @"rows": @[ @"Open the iPad's Settings, then Accessibility, then Guided Access.",
                       @"Turn on Guided Access and set a passcode. You can also turn on Face ID or Touch ID there." ],
           @"footer": @"iPadOS acts on shortcuts like Cmd+Space and on three-finger trackpad swipes before any app sees them. Guided Access turns them off, so the keys go to your PC." },
        @{ @"title": @"Lock",
           @"rows": @[ @"Start a stream and triple-click the top button (or the Home button).",
                       @"The first time, keep Touch and Keyboards on under Options, then tap Start." ] },
        @{ @"title": @"Unlock",
           @"rows": @[ @"Triple-click the same button and enter the passcode." ],
           @"footer": @"Ctrl+Option+Shift+Z frees the pointer but leaves the iPad locked. Only the triple-click ends the lock, because Apple doesn't let apps do it." },
        @{ @"title": @"Lock automatically",
           @"rows": @[ @"In the Shortcuts app, open Automation and add a new one.",
                       @"Choose App, pick Sunward, then Is Opened and Run Immediately.",
                       @"Search for the Guided Access action and choose to start it." ],
           @"footer": @"Opening Sunward then locks the iPad by itself." },
    ];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = MLBackgroundColor();
    self.tableView.tintColor = MLTintColor();
    self.tableView.allowsSelection = NO;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return _sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [_sections[section][@"rows"] count];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return _sections[section][@"title"];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return _sections[section][@"footer"];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:@"step"];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"step"];
    }
    UIListContentConfiguration* content = [cell defaultContentConfiguration];
    content.text = _sections[indexPath.section][@"rows"][indexPath.row];
    content.textProperties.color = MLTextColor();
    content.image = [UIImage systemImageNamed:[NSString stringWithFormat:@"%ld.circle.fill", (long)indexPath.row + 1]];
    content.imageProperties.tintColor = MLTintColor();
    cell.contentConfiguration = content;
    cell.backgroundColor = MLCardColor();
    return cell;
}

@end

// Rows of the Keyboard & Stream section (also the tags of their switches)
typedef NS_ENUM(NSInteger, MLKeyboardRow) {
    MLKeyboardRowMacShortcuts = 100,
    MLKeyboardRowMenuButton,
    // iPad only
    MLKeyboardRowLock,
    MLKeyboardRowLockReminder,
};

typedef NS_ENUM(NSInteger, MLTrackpadSection) {
    MLTrackpadSectionPointer = 0,
    MLTrackpadSectionPinch,
    MLTrackpadSectionTaps,
    MLTrackpadSectionThreeFinger,
    MLTrackpadSectionFourFinger,
    MLTrackpadSectionKeyboard,
    MLTrackpadSectionReset,
    MLTrackpadSectionCount
};

typedef NS_ENUM(NSInteger, MLPointerRow) {
    MLPointerRowPointerSpeed = 0,
    MLPointerRowScrollSpeed,
    MLPointerRowNaturalScrolling,
    MLPointerRowInertia,
    MLPointerRowHorizontal,
    MLPointerRowAcceleration,
    MLPointerRowTapToDrag,
    MLPointerRowThreeFingerDrag,
    MLPointerRowHaptics,
    MLPointerRowCount
};

@interface MLTrackpadSettingsViewController : UITableViewController
@end

@implementation MLTrackpadSettingsViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    self.title = @"Trackpad & Keyboard";
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.tableView.backgroundColor = MLBackgroundColor();
    self.tableView.tintColor = MLTintColor();
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(done)];
}

- (void)done {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSArray<NSNumber*>*)gesturesForSection:(NSInteger)section {
    switch (section) {
        case MLTrackpadSectionTaps:
            return @[@(MLTrackpadGestureTwoFingerTap), @(MLTrackpadGestureTwoFingerDoubleTap),
                     @(MLTrackpadGestureThreeFingerTap), @(MLTrackpadGestureFourFingerTap)];
        case MLTrackpadSectionThreeFinger:
            return @[@(MLTrackpadGestureThreeFingerSwipeLeft), @(MLTrackpadGestureThreeFingerSwipeRight),
                     @(MLTrackpadGestureThreeFingerSwipeUp), @(MLTrackpadGestureThreeFingerSwipeDown)];
        case MLTrackpadSectionFourFinger:
            return @[@(MLTrackpadGestureFourFingerSwipeLeft), @(MLTrackpadGestureFourFingerSwipeRight),
                     @(MLTrackpadGestureFourFingerSwipeUp), @(MLTrackpadGestureFourFingerSwipeDown)];
        default:
            return @[];
    }
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return MLTrackpadSectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case MLTrackpadSectionPointer: return MLPointerRowCount;
        case MLTrackpadSectionPinch: return 1;
        case MLTrackpadSectionKeyboard: return [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad ? 4 : 2;
        case MLTrackpadSectionReset: return 1;
        default: return [self gesturesForSection:section].count;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case MLTrackpadSectionPointer: return @"Point & Scroll";
        case MLTrackpadSectionPinch: return @"Zoom";
        case MLTrackpadSectionTaps: return @"Taps";
        case MLTrackpadSectionThreeFinger: return @"Three-Finger Swipes";
        case MLTrackpadSectionFourFinger: return @"Four-Finger Swipes";
        case MLTrackpadSectionKeyboard: return @"Keyboard & Stream";
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    switch (section) {
        case MLTrackpadSectionPointer:
            return @"One finger moves the pointer. Tap to click, touch and hold to drag. Two fingers scroll.";
        case MLTrackpadSectionPinch:
            return @"Pinch to zoom, then move both fingers to pan. Double-tap with two fingers to reset.";
        case MLTrackpadSectionThreeFinger:
            return MLTrackpadSettings.threeFingerDrag ? @"Three-finger swipes are off while three-finger drag is on." : nil;
        case MLTrackpadSectionFourFinger:
            return @"Desktop and window shortcuts are sent as Windows keyboard shortcuts.";
        case MLTrackpadSectionKeyboard:
            return @"Cmd works as Ctrl. Cmd+Tab is Alt+Tab, Cmd+Space is Windows search, Cmd+Q is Alt+F4, Cmd+← and → go to the line start and end, Option+← and → move by word, Cmd+Shift+4 is Snipping Tool, Ctrl+← and → switch desktops.\n\nDuring a stream the mouse and keyboard stay in the stream. Ctrl+Option+Shift+Z releases them and captures them again, Ctrl+Option+Shift+Q ends the stream.";
        default:
            return nil;
    }
}

- (void)styleCell:(UITableViewCell*)cell {
    cell.backgroundColor = MLCardColor();
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    for (UIView* view in [cell.contentView.subviews copy]) {
        if (view.tag == 0x51) {
            [view removeFromSuperview];
        }
    }
}

- (UITableViewCell*)switchCellWithTitle:(NSString*)title symbol:(NSString*)symbol on:(BOOL)on tag:(NSInteger)tag {
    UITableViewCell* cell = [self.tableView dequeueReusableCellWithIdentifier:@"switch"];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"switch"];
    }
    [self styleCell:cell];
    UIListContentConfiguration* content = [cell defaultContentConfiguration];
    content.text = title;
    content.textProperties.color = MLTextColor();
    content.image = [UIImage systemImageNamed:symbol];
    content.imageProperties.tintColor = MLTintColor();
    cell.contentConfiguration = content;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    UISwitch* toggle = [[UISwitch alloc] init];
    toggle.on = on;
    toggle.onTintColor = MLPrimaryColor();
    toggle.tag = tag;
    [toggle addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = toggle;
    return cell;
}

- (UITableViewCell*)sliderCellWithTitle:(NSString*)title value:(float)value tag:(NSInteger)tag {
    UITableViewCell* cell = [self.tableView dequeueReusableCellWithIdentifier:@"slider"];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"slider"];
    }
    [self styleCell:cell];
    cell.contentConfiguration = nil;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    UILabel* label = [[UILabel alloc] init];
    label.tag = 0x51;
    label.text = [NSString stringWithFormat:@"%@  %.1f×", title, value];
    label.textColor = MLTextColor();
    label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    label.translatesAutoresizingMaskIntoConstraints = NO;

    UISlider* slider = [[UISlider alloc] init];
    slider.tag = 0x51;
    slider.minimumValue = 0.5;
    slider.maximumValue = 3.0;
    slider.value = value;
    slider.minimumTrackTintColor = MLTintColor();
    slider.translatesAutoresizingMaskIntoConstraints = NO;
    slider.accessibilityLabel = title;
    objc_setAssociatedObject(slider, "label", label, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(slider, "title", title, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(slider, "kind", @(tag), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [slider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];

    [cell.contentView addSubview:label];
    [cell.contentView addSubview:slider];
    UILayoutGuide* margins = cell.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [label.topAnchor constraintEqualToAnchor:margins.topAnchor],
        [label.leadingAnchor constraintEqualToAnchor:margins.leadingAnchor],
        [label.trailingAnchor constraintEqualToAnchor:margins.trailingAnchor],
        [slider.topAnchor constraintEqualToAnchor:label.bottomAnchor constant:8],
        [slider.leadingAnchor constraintEqualToAnchor:margins.leadingAnchor],
        [slider.trailingAnchor constraintEqualToAnchor:margins.trailingAnchor],
        [slider.bottomAnchor constraintEqualToAnchor:margins.bottomAnchor],
    ]];
    return cell;
}

- (UITableViewCell*)valueCellWithTitle:(NSString*)title value:(NSString*)value symbol:(NSString*)symbol {
    UITableViewCell* cell = [self.tableView dequeueReusableCellWithIdentifier:@"value"];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"value"];
    }
    [self styleCell:cell];
    UIListContentConfiguration* content = [UIListContentConfiguration valueCellConfiguration];
    content.text = title;
    content.textProperties.color = MLTextColor();
    content.secondaryText = value;
    content.secondaryTextProperties.color = MLMutedTextColor();
    content.image = [UIImage systemImageNamed:symbol];
    content.imageProperties.tintColor = MLTintColor();
    cell.contentConfiguration = content;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    switch (indexPath.section) {
        case MLTrackpadSectionPointer:
            switch (indexPath.row) {
                case MLPointerRowPointerSpeed:
                    return [self sliderCellWithTitle:@"Pointer speed" value:MLTrackpadSettings.pointerSpeed tag:MLPointerRowPointerSpeed];
                case MLPointerRowScrollSpeed:
                    return [self sliderCellWithTitle:@"Scroll speed" value:MLTrackpadSettings.scrollSpeed tag:MLPointerRowScrollSpeed];
                case MLPointerRowNaturalScrolling:
                    return [self switchCellWithTitle:@"Natural scrolling" symbol:@"arrow.up.arrow.down" on:MLTrackpadSettings.naturalScrolling tag:indexPath.row];
                case MLPointerRowInertia:
                    return [self switchCellWithTitle:@"Momentum scrolling" symbol:@"wind" on:MLTrackpadSettings.inertialScrolling tag:indexPath.row];
                case MLPointerRowHorizontal:
                    return [self switchCellWithTitle:@"Horizontal scrolling" symbol:@"arrow.left.arrow.right" on:MLTrackpadSettings.horizontalScrolling tag:indexPath.row];
                case MLPointerRowAcceleration:
                    return [self switchCellWithTitle:@"Pointer acceleration" symbol:@"speedometer" on:MLTrackpadSettings.pointerAcceleration tag:indexPath.row];
                case MLPointerRowTapToDrag:
                    return [self switchCellWithTitle:@"Double-tap and hold to drag" symbol:@"hand.draw" on:MLTrackpadSettings.tapToDrag tag:indexPath.row];
                case MLPointerRowThreeFingerDrag:
                    return [self switchCellWithTitle:@"Three-finger drag" symbol:@"hand.point.up.left.and.text" on:MLTrackpadSettings.threeFingerDrag tag:indexPath.row];
                default:
                    return [self switchCellWithTitle:@"Haptic feedback" symbol:@"iphone.radiowaves.left.and.right" on:MLTrackpadSettings.gestureHaptics tag:indexPath.row];
            }
        case MLTrackpadSectionPinch:
            return [self valueCellWithTitle:@"Pinch with two fingers"
                                      value:[MLTrackpadSettings nameForPinchMode:MLTrackpadSettings.pinchMode]
                                     symbol:@"arrow.up.left.and.arrow.down.right"];
        case MLTrackpadSectionKeyboard:
            switch (MLKeyboardRowMacShortcuts + indexPath.row) {
                case MLKeyboardRowMacShortcuts:
                    return [self switchCellWithTitle:@"Mac shortcuts as Windows shortcuts" symbol:@"command" on:KeyboardSupport.macShortcuts tag:MLKeyboardRowMacShortcuts];
                case MLKeyboardRowMenuButton:
                    return [self switchCellWithTitle:@"Round menu button during a stream" symbol:@"slider.horizontal.3" on:MLStreamMenu.showsButton tag:MLKeyboardRowMenuButton];
                case MLKeyboardRowLock:
                    return [self valueCellWithTitle:@"Full iPad lock" value:UIAccessibilityIsGuidedAccessEnabled() ? @"On" : @"How to" symbol:@"lock"];
                default:
                    return [self switchCellWithTitle:@"Remind me to lock the iPad" symbol:@"bell" on:MLStreamMenu.remindsToLock tag:MLKeyboardRowLockReminder];
            }
        case MLTrackpadSectionReset: {
            UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:@"reset"];
            if (cell == nil) {
                cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"reset"];
            }
            [self styleCell:cell];
            UIListContentConfiguration* content = [cell defaultContentConfiguration];
            content.text = @"Reset to Defaults";
            content.textProperties.color = MLErrorColor();
            content.textProperties.alignment = UIListContentTextAlignmentCenter;
            cell.contentConfiguration = content;
            return cell;
        }
        default: {
            MLTrackpadGesture gesture = (MLTrackpadGesture)[[self gesturesForSection:indexPath.section][indexPath.row] integerValue];
            UITableViewCell* cell = [self valueCellWithTitle:[MLTrackpadSettings nameForGesture:gesture]
                                                       value:[MLTrackpadSettings nameForAction:[MLTrackpadSettings actionForGesture:gesture]]
                                                      symbol:[MLTrackpadSettings symbolForGesture:gesture]];
            if (indexPath.section == MLTrackpadSectionThreeFinger && MLTrackpadSettings.threeFingerDrag) {
                cell.contentView.alpha = 0.4;
                cell.userInteractionEnabled = NO;
            }
            else {
                cell.contentView.alpha = 1.0;
                cell.userInteractionEnabled = YES;
            }
            return cell;
        }
    }
}

- (void)switchChanged:(UISwitch*)sender {
    MLHapticSelection();
    switch (sender.tag) {
        case MLPointerRowNaturalScrolling: MLTrackpadSettings.naturalScrolling = sender.on; break;
        case MLPointerRowInertia: MLTrackpadSettings.inertialScrolling = sender.on; break;
        case MLPointerRowHorizontal: MLTrackpadSettings.horizontalScrolling = sender.on; break;
        case MLPointerRowAcceleration: MLTrackpadSettings.pointerAcceleration = sender.on; break;
        case MLPointerRowTapToDrag: MLTrackpadSettings.tapToDrag = sender.on; break;
        case MLPointerRowThreeFingerDrag:
            MLTrackpadSettings.threeFingerDrag = sender.on;
            [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:MLTrackpadSectionThreeFinger] withRowAnimation:UITableViewRowAnimationFade];
            break;
        case MLPointerRowHaptics: MLTrackpadSettings.gestureHaptics = sender.on; break;
        case MLKeyboardRowMacShortcuts: KeyboardSupport.macShortcuts = sender.on; break;
        case MLKeyboardRowMenuButton: MLStreamMenu.showsButton = sender.on; break;
        case MLKeyboardRowLockReminder: MLStreamMenu.remindsToLock = sender.on; break;
        default: break;
    }
}

- (void)sliderChanged:(UISlider*)slider {
    // Snap to tenths
    float value = roundf(slider.value * 10.0f) / 10.0f;
    NSInteger kind = [objc_getAssociatedObject(slider, "kind") integerValue];
    if (kind == MLPointerRowPointerSpeed) {
        MLTrackpadSettings.pointerSpeed = value;
    }
    else {
        MLTrackpadSettings.scrollSpeed = value;
    }
    UILabel* label = objc_getAssociatedObject(slider, "label");
    NSString* title = objc_getAssociatedObject(slider, "title");
    label.text = [NSString stringWithFormat:@"%@  %.1f×", title, value];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    __weak typeof(self) weakSelf = self;

    if (indexPath.section == MLTrackpadSectionPinch) {
        NSMutableArray* options = [NSMutableArray array];
        for (NSInteger mode = MLTrackpadPinchZoomStream; mode <= MLTrackpadPinchOff; mode++) {
            [options addObject:[MLTrackpadSettings nameForPinchMode:(MLTrackpadPinchMode)mode]];
        }
        MLChoiceViewController* picker = [[MLChoiceViewController alloc] initWithTitle:@"Pinch" options:options selected:MLTrackpadSettings.pinchMode handler:^(NSInteger choice) {
            [MLTrackpadSettings setPinchMode:(MLTrackpadPinchMode)choice];
            [weakSelf.tableView reloadData];
        }];
        [self.navigationController pushViewController:picker animated:YES];
    }
    else if (indexPath.section == MLTrackpadSectionReset) {
        UIAlertController* alert = [UIAlertController alertControllerWithTitle:@"Reset trackpad and keyboard settings?"
                                                                       message:@"All gestures, speeds and options go back to their defaults."
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Reset" style:UIAlertActionStyleDestructive handler:^(UIAlertAction* action) {
            [MLTrackpadSettings resetToDefaults];
            [weakSelf.tableView reloadData];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
    }
    else if (indexPath.section == MLTrackpadSectionKeyboard) {
        if (MLKeyboardRowMacShortcuts + indexPath.row == MLKeyboardRowLock) {
            [self.navigationController pushViewController:[[MLLockGuideViewController alloc] init] animated:YES];
        }
    }
    else if (indexPath.section != MLTrackpadSectionPointer) {
        MLTrackpadGesture gesture = (MLTrackpadGesture)[[self gesturesForSection:indexPath.section][indexPath.row] integerValue];
        NSMutableArray* options = [NSMutableArray array];
        for (NSInteger action = 0; action < MLTrackpadActionCount; action++) {
            [options addObject:[MLTrackpadSettings nameForAction:(MLTrackpadAction)action]];
        }
        NSString* title = [MLTrackpadSettings nameForGesture:gesture];
        if (indexPath.section == MLTrackpadSectionThreeFinger) {
            title = [@"3 fingers: " stringByAppendingString:title];
        }
        else if (indexPath.section == MLTrackpadSectionFourFinger) {
            title = [@"4 fingers: " stringByAppendingString:title];
        }
        MLChoiceViewController* picker = [[MLChoiceViewController alloc] initWithTitle:title options:options selected:[MLTrackpadSettings actionForGesture:gesture] handler:^(NSInteger choice) {
            [MLTrackpadSettings setAction:(MLTrackpadAction)choice forGesture:gesture];
            [weakSelf.tableView reloadData];
        }];
        [self.navigationController pushViewController:picker animated:YES];
    }
}

@end

@implementation SettingsViewController {
    NSInteger _bitrate;
    NSInteger _lastSelectedResolutionIndex;
    BOOL _safeAreaPadded;
    CGSize _resolutionTable[RESOLUTION_TABLE_SIZE];
    CGSize _lastWindowSize;
    UIEdgeInsets _lastWindowSafeAreaInsets;
    CGFloat _lastWindowNativeScale;
}

@dynamic overrideUserInterfaceStyle;

static NSString* bitrateFormat = @"Bitrate: %.1f Mbps";
static const int bitrateTable[] = {
    500,
    1000,
    1500,
    2000,
    2500,
    3000,
    4000,
    5000,
    6000,
    7000,
    8000,
    9000,
    10000,
    12000,
    15000,
    18000,
    20000,
    30000,
    40000,
    50000,
    60000,
    70000,
    80000,
    100000,
    120000,
    150000,
};

-(int)getSliderValueForBitrate:(NSInteger)bitrate {
    int i;
    
    for (i = 0; i < (sizeof(bitrateTable) / sizeof(*bitrateTable)); i++) {
        if (bitrate <= bitrateTable[i]) {
            return i;
        }
    }
    
    // Return the last entry in the table
    return i - 1;
}

- (UIWindow *)activeWindow {
    UIWindow *window = self.view.window ?: ((AppDelegate *)[UIApplication sharedApplication].delegate).window;
    if (window == nil) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                UIWindowScene *windowScene = (UIWindowScene*)scene;
                window = windowScene.keyWindow ?: windowScene.windows.firstObject;
                if (window != nil) {
                    break;
                }
            }
        }
    }
    return window;
}

// The safe area and full screen resolutions depend on the display we're
// shown on, which can change while we're alive (like when an iPhone Duo is
// folded or unfolded), so we recompute them whenever our window metrics change.
- (BOOL)updateDisplayResolutions {
    UIWindow *window = [self activeWindow];
    if (window == nil) {
        return NO;
    }

    CGSize windowSize = window.bounds.size;
    UIEdgeInsets safeInsets = window.safeAreaInsets;
    CGFloat nativeScale = (window.windowScene.screen ?: window.screen).nativeScale;
    if (CGSizeEqualToSize(windowSize, _lastWindowSize) &&
        UIEdgeInsetsEqualToEdgeInsets(safeInsets, _lastWindowSafeAreaInsets) &&
        nativeScale == _lastWindowNativeScale) {
        return NO;
    }

    _lastWindowSize = windowSize;
    _lastWindowSafeAreaInsets = safeInsets;
    _lastWindowNativeScale = nativeScale;

    _resolutionTable[RESOLUTION_TABLE_SAFE_AREA_INDEX] = [Utils getDisplayResolutionForWindow:window safeArea:YES];
    _resolutionTable[RESOLUTION_TABLE_FULL_INDEX] = [Utils getDisplayResolutionForWindow:window safeArea:NO];
    return YES;
}

- (void)refreshDisplayResolutions {
    NSInteger selectedResolution = [self.resolutionSelector selectedSegmentIndex];
    BOOL lastSegmentSelected = selectedResolution + 1 == [self.resolutionSelector numberOfSegments];
    if ([self updateDisplayResolutions] && !lastSegmentSelected &&
        (selectedResolution == RESOLUTION_TABLE_SAFE_AREA_INDEX || selectedResolution == RESOLUTION_TABLE_FULL_INDEX)) {
        [self updateResolutionDisplayViewText];
    }
}

// This view is rooted at a ScrollView. To make it scrollable,
// we'll update content size here.
-(void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self refreshDisplayResolutions];

    CGFloat highestViewY = 0;
    
    // Enumerate the scroll view's subviews looking for the
    // highest view Y value to set our scroll view's content
    // size.
    for (UIView* view in self.scrollView.subviews) {
        // UIScrollViews have 2 default child views
        // which represent the horizontal and vertical scrolling
        // indicators. Ignore any views we don't recognize.
        if (![view isKindOfClass:[UILabel class]] &&
            ![view isKindOfClass:[UISegmentedControl class]] &&
            ![view isKindOfClass:[UISlider class]] &&
            ![view isKindOfClass:[UIButton class]]) {
            continue;
        }
        
        CGFloat currentViewY = view.frame.origin.y + view.frame.size.height;
        if (currentViewY > highestViewY) {
            highestViewY = currentViewY;
        }
    }
    
    // Add a bit of padding so the view doesn't end right at the button of the display
    self.scrollView.contentSize = CGSizeMake(self.scrollView.contentSize.width,
                                             highestViewY + 20);
}

// Adjust the subviews for the safe area on the iPhone X.
- (void)viewSafeAreaInsetsDidChange {
    [super viewSafeAreaInsetsDidChange];
    
    // HACK: The official safe area is much too large for our purposes
    // so we'll just use the presence of any safe area to indicate we should
    // pad by 20. The safe area can change many times (like when an iPhone Duo
    // is folded or unfolded), so only pad once and remove it when not needed.
    BOOL needsPadding = self.view.safeAreaInsets.left >= 20 || self.view.safeAreaInsets.right >= 20;
    if (needsPadding != _safeAreaPadded) {
        for (UIView* view in self.view.subviews) {
            view.frame = CGRectOffset(view.frame, needsPadding ? 20 : -20, 0);
        }
        _safeAreaPadded = needsPadding;
    }

    [self refreshDisplayResolutions];
}

- (BOOL)isCustomResolution:(CGSize)res {
    if (res.width <= 0 || res.height <= 0) {
        return NO;
    }

    // Only compare against the fixed resolutions, since a custom resolution
    // can match the display-dependent ones on some displays but not others
    for (int i = 0; i < RESOLUTION_TABLE_SAFE_AREA_INDEX; i++) {
        if (res.width == _resolutionTable[i].width && res.height == _resolutionTable[i].height) {
            return NO;
        }
    }
    
    return YES;
}

// Older versions saved the safe area and full screen resolutions as the size of
// the display they were chosen on, computed from the window size and UI scale.
- (BOOL)isLegacyDisplayResolution:(CGSize)res safeArea:(BOOL)safeArea {
    UIWindow *window = [self activeWindow];
    CGFloat width = window.frame.size.width;
    if (safeArea) {
        width -= window.safeAreaInsets.left + window.safeAreaInsets.right;
    }
    return window != nil &&
        (NSInteger)res.width == (NSInteger)(width * window.screen.scale) &&
        (NSInteger)res.height == (NSInteger)(window.frame.size.height * window.screen.scale);
}

- (void)applyTheme {
    self.view.backgroundColor = MLBackgroundColor();
    self.scrollView.backgroundColor = [UIColor clearColor];
    self.view.tintColor = MLTintColor();

    NSArray<UISegmentedControl*>* selectors = @[
        self.framerateSelector, self.resolutionSelector, self.videoScalingSelector,
        self.touchModeSelector, self.onscreenControlSelector, self.optimizeSettingsSelector,
        self.multiControllerSelector, self.swapABXYButtonsSelector, self.audioOnPCSelector,
        self.codecSelector, self.hdrSelector, self.framePacingSelector, self.statsOverlaySelector
    ];
    for (UISegmentedControl* selector in selectors) {
        if (![selector isKindOfClass:[UISegmentedControl class]]) {
            continue;
        }
        selector.backgroundColor = MLCardColor();
        selector.selectedSegmentTintColor = MLPrimaryColor();
        [selector setTitleTextAttributes:@{ NSForegroundColorAttributeName: MLMutedTextColor(),
                                            NSFontAttributeName: [UIFont systemFontOfSize:13 weight:UIFontWeightMedium] }
                                forState:UIControlStateNormal];
        [selector setTitleTextAttributes:@{ NSForegroundColorAttributeName: [UIColor whiteColor],
                                            NSFontAttributeName: [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold] }
                                forState:UIControlStateSelected];
        [selector addTarget:self action:@selector(themeSelectionChanged:) forControlEvents:UIControlEventValueChanged];
    }

    self.bitrateSlider.minimumTrackTintColor = MLTintColor();
    self.bitrateSlider.maximumTrackTintColor = MLCardRaisedColor();
    self.bitrateLabel.textColor = MLTextColor();
    self.resolutionDisplayView.backgroundColor = MLCardColor();
}

- (void)addTrackpadGesturesButton {
    CGRect anchor = self.touchModeSelector.frame;
    CGFloat height = 44;
    CGFloat inserted = height + 14;

    // Make room below the touch mode selector (the storyboard uses fixed frames)
    for (UIView* view in self.scrollView.subviews) {
        if (view.frame.origin.y > CGRectGetMaxY(anchor)) {
            view.frame = CGRectOffset(view.frame, 0, inserted);
        }
    }

    UIButtonConfiguration* config = [UIButtonConfiguration filledButtonConfiguration];
    config.title = @"Trackpad & Keyboard";
    config.subtitle = @"Gestures, scrolling, Mac shortcuts";
    config.image = [UIImage systemImageNamed:@"hand.draw"];
    config.imagePadding = 10;
    config.baseBackgroundColor = MLCardRaisedColor();
    config.baseForegroundColor = MLTextColor();
    config.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    config.titleAlignment = UIButtonConfigurationTitleAlignmentLeading;
    config.contentInsets = NSDirectionalEdgeInsetsMake(6, 12, 6, 12);

    UIButton* button = [UIButton buttonWithConfiguration:config primaryAction:nil];
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    button.frame = CGRectMake(anchor.origin.x, CGRectGetMaxY(anchor) + 10, anchor.size.width, height);
    button.autoresizingMask = self.touchModeSelector.autoresizingMask;
    button.accessibilityHint = @"Choose what trackpad taps, swipes and pinches do";
    [button addTarget:self action:@selector(showTrackpadGestures) forControlEvents:UIControlEventTouchUpInside];
    [self.scrollView addSubview:button];
}

- (void)showTrackpadGestures {
    MLHapticTap();
    UINavigationController* nav = [[UINavigationController alloc] initWithRootViewController:[[MLTrackpadSettingsViewController alloc] init]];
    nav.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    nav.navigationBar.tintColor = MLTintColor();
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    UIViewController* presenter = self;
    while (presenter.presentedViewController != nil) {
        presenter = presenter.presentedViewController;
    }
    [presenter presentViewController:nav animated:YES completion:nil];
}

- (void)themeSelectionChanged:(id)sender {
    MLHapticSelection();
}

- (void)viewDidLoad {
    [super viewDidLoad];

    // Always run settings in dark mode because we want the light fonts
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [self applyTheme];
    [self addTrackpadGesturesButton];
    
    DataManager* dataMan = [[DataManager alloc] init];
    TemporarySettings* currentSettings = [dataMan getSettings];
    
    // Ensure we pick a bitrate that falls exactly onto a slider notch
    _bitrate = bitrateTable[[self getSliderValueForBitrate:[currentSettings.bitrate intValue]]];

    self.resolutionDisplayView.layer.cornerRadius = 10;
    self.resolutionDisplayView.clipsToBounds = YES;
    UITapGestureRecognizer *resolutionDisplayViewTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(resolutionDisplayViewTapped:)];
    [self.resolutionDisplayView addGestureRecognizer:resolutionDisplayViewTap];
    
    _resolutionTable[0] = CGSizeMake(640, 360);
    _resolutionTable[1] = CGSizeMake(1280, 720);
    _resolutionTable[2] = CGSizeMake(1920, 1080);
    _resolutionTable[3] = CGSizeMake(3840, 2160);
    [self updateDisplayResolutions]; // safe area and full screen

    CGSize savedRes = CGSizeMake([currentSettings.width integerValue], [currentSettings.height integerValue]);

    // Treat display sizes saved by older versions as the display-matching options
    // they were chosen from, so they're saved as such and follow the display
    BOOL legacyFull = (currentSettings.resolutionMode == RESOLUTION_MODE_FIXED) && [self isCustomResolution:savedRes] && [self isLegacyDisplayResolution:savedRes safeArea:NO];
    BOOL legacySafeArea = (currentSettings.resolutionMode == RESOLUTION_MODE_FIXED) && [self isCustomResolution:savedRes] && !legacyFull && [self isLegacyDisplayResolution:savedRes safeArea:YES];

    // Don't populate the custom entry unless we have a custom resolution
    if (currentSettings.resolutionMode == RESOLUTION_MODE_FIXED && [self isCustomResolution:savedRes] && !legacyFull && !legacySafeArea) {
        _resolutionTable[RESOLUTION_TABLE_CUSTOM_INDEX] = savedRes;
    }
    else {
        _resolutionTable[RESOLUTION_TABLE_CUSTOM_INDEX] = CGSizeMake(0, 0);
    }
    
    NSInteger framerate;
    switch ([currentSettings.framerate integerValue]) {
        case 30:
            framerate = 0;
            break;
        default:
        case 60:
            framerate = 1;
            break;
        case 120:
            framerate = 2;
            break;
    }

    NSInteger resolution = 1;
    if (currentSettings.resolutionMode == RESOLUTION_MODE_SAFE_AREA || legacySafeArea) {
        resolution = RESOLUTION_TABLE_SAFE_AREA_INDEX;
    }
    else if (currentSettings.resolutionMode == RESOLUTION_MODE_FULL || legacyFull) {
        resolution = RESOLUTION_TABLE_FULL_INDEX;
    }
    else if ([self isCustomResolution:_resolutionTable[RESOLUTION_TABLE_CUSTOM_INDEX]]) {
        resolution = RESOLUTION_TABLE_CUSTOM_INDEX;
    }
    else {
        for (int i = 0; i < RESOLUTION_TABLE_SAFE_AREA_INDEX; i++) {
            if ((int) _resolutionTable[i].height == [currentSettings.height intValue]
                && (int) _resolutionTable[i].width == [currentSettings.width intValue]) {
                resolution = i;
                break;
            }
        }
    }

    // Only show the 120 FPS option if we have a > 60-ish Hz display
    UIWindow *window = [self activeWindow];
    UIScreen *screen = window.windowScene.screen ?: window.screen ?: [UIScreen mainScreen];
    if (screen.maximumFramesPerSecond <= 62) {
        [self.framerateSelector removeSegmentAtIndex:2 animated:NO];
        if (framerate >= 2) {
            framerate = 1;
        }
    }

    // Disable codec selector segments for unsupported codecs
    if (!VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1)) {
        [self.codecSelector removeSegmentAtIndex:2 animated:NO];
    }
    if (!VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC)) {
        [self.codecSelector removeSegmentAtIndex:1 animated:NO];

        // Only enable the 4K option for "recent" devices. We'll judge that by whether
        // they support HEVC decoding (A9 or later).
        [self.resolutionSelector setEnabled:NO forSegmentAtIndex:3];
    }
    switch (currentSettings.preferredCodec) {
        case CODEC_PREF_AUTO:
            [self.codecSelector setSelectedSegmentIndex:self.codecSelector.numberOfSegments - 1];
            break;
            
        case CODEC_PREF_AV1:
            [self.codecSelector setSelectedSegmentIndex:2];
            break;
            
        case CODEC_PREF_HEVC:
            [self.codecSelector setSelectedSegmentIndex:1];
            break;
            
        case CODEC_PREF_H264:
            [self.codecSelector setSelectedSegmentIndex:0];
            break;
    }
    
    if (!VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC) || !(AVPlayer.availableHDRModes & AVPlayerHDRModeHDR10)) {
        [self.hdrSelector removeAllSegments];
        [self.hdrSelector insertSegmentWithTitle:@"Unsupported on this device" atIndex:0 animated:NO];
        [self.hdrSelector setEnabled:NO];
    }
    else {
        [self.hdrSelector setSelectedSegmentIndex:currentSettings.enableHdr ? 1 : 0];
    }
    
    [self.videoScalingSelector setSelectedSegmentIndex:currentSettings.videoScalingMode];
    [self.touchModeSelector setSelectedSegmentIndex:currentSettings.absoluteTouchMode ? 1 : 0];
    [self.touchModeSelector addTarget:self action:@selector(touchModeChanged) forControlEvents:UIControlEventValueChanged];
    [self.statsOverlaySelector setSelectedSegmentIndex:currentSettings.statsOverlay ? 1 : 0];
    [self.optimizeSettingsSelector setSelectedSegmentIndex:currentSettings.optimizeGames ? 1 : 0];
    [self.framePacingSelector setSelectedSegmentIndex:currentSettings.useFramePacing ? 1 : 0];
    [self.multiControllerSelector setSelectedSegmentIndex:currentSettings.multiController ? 1 : 0];
    [self.swapABXYButtonsSelector setSelectedSegmentIndex:currentSettings.swapABXYButtons ? 1 : 0];
    [self.audioOnPCSelector setSelectedSegmentIndex:currentSettings.playAudioOnPC ? 1 : 0];
    NSInteger onscreenControls = [currentSettings.onscreenControls integerValue];
    _lastSelectedResolutionIndex = resolution;
    [self.resolutionSelector setSelectedSegmentIndex:resolution];
    [self.resolutionSelector addTarget:self action:@selector(newResolutionChosen) forControlEvents:UIControlEventValueChanged];
    [self.framerateSelector setSelectedSegmentIndex:framerate];
    [self.framerateSelector addTarget:self action:@selector(updateBitrate) forControlEvents:UIControlEventValueChanged];
    [self.onscreenControlSelector setSelectedSegmentIndex:onscreenControls];
    [self.onscreenControlSelector setEnabled:!currentSettings.absoluteTouchMode];
    [self.bitrateSlider setMinimumValue:0];
    [self.bitrateSlider setMaximumValue:(sizeof(bitrateTable) / sizeof(*bitrateTable)) - 1];
    [self.bitrateSlider setValue:[self getSliderValueForBitrate:_bitrate] animated:YES];
    [self.bitrateSlider addTarget:self action:@selector(bitrateSliderMoved) forControlEvents:UIControlEventValueChanged];
    [self updateBitrateText];
    [self updateResolutionDisplayViewText];
}

- (void) touchModeChanged {
    // Disable on-screen controls in absolute touch mode
    [self.onscreenControlSelector setEnabled:[self.touchModeSelector selectedSegmentIndex] == 0];
}

- (void) updateBitrate {
    NSInteger fps = [self getChosenFrameRate];
    NSInteger width = [self getChosenStreamWidth];
    NSInteger height = [self getChosenStreamHeight];
    NSInteger defaultBitrate;
    
    // This logic is shamelessly stolen from Moonlight Qt:
    // https://github.com/moonlight-stream/moonlight-qt/blob/master/app/settings/streamingpreferences.cpp
    
    // Don't scale bitrate linearly beyond 60 FPS. It's definitely not a linear
    // bitrate increase for frame rate once we get to values that high.
    float frameRateFactor = (fps <= 60 ? fps : (sqrtf(fps / 60.f) * 60.f)) / 30.f;

    // TODO: Collect some empirical data to see if these defaults make sense.
    // We're just using the values that the Shield used, as we have for years.
    struct {
        NSInteger pixels;
        int factor;
    } resTable[] = {
        { 640 * 360, 1 },
        { 854 * 480, 2 },
        { 1280 * 720, 5 },
        { 1920 * 1080, 10 },
        { 2560 * 1440, 20 },
        { 3840 * 2160, 40 },
        { -1, -1 }
    };

    // Calculate the resolution factor by linear interpolation of the resolution table
    float resolutionFactor;
    NSInteger pixels = width * height;
    for (int i = 0;; i++) {
        if (pixels == resTable[i].pixels) {
            // We can bail immediately for exact matches
            resolutionFactor = resTable[i].factor;
            break;
        }
        else if (pixels < resTable[i].pixels) {
            if (i == 0) {
                // Never go below the lowest resolution entry
                resolutionFactor = resTable[i].factor;
            }
            else {
                // Interpolate between the entry greater than the chosen resolution (i) and the entry less than the chosen resolution (i-1)
                resolutionFactor = ((float)(pixels - resTable[i-1].pixels) / (resTable[i].pixels - resTable[i-1].pixels)) * (resTable[i].factor - resTable[i-1].factor) + resTable[i-1].factor;
            }
            break;
        }
        else if (resTable[i].pixels == -1) {
            // Never go above the highest resolution entry
            resolutionFactor = resTable[i-1].factor;
            break;
        }
    }

    defaultBitrate = round(resolutionFactor * frameRateFactor) * 1000;
    _bitrate = MIN(defaultBitrate, 100000);
    [self.bitrateSlider setValue:[self getSliderValueForBitrate:_bitrate] animated:YES];
    
    [self updateBitrateText];
}

- (void) newResolutionChosen {
    BOOL lastSegmentSelected = [self.resolutionSelector selectedSegmentIndex] + 1 == [self.resolutionSelector numberOfSegments];
    if (lastSegmentSelected) {
        [self promptCustomResolutionDialog];
    }
    else {
        [self updateBitrate];
        [self updateResolutionDisplayViewText];
        _lastSelectedResolutionIndex = [self.resolutionSelector selectedSegmentIndex];
    }
}

- (void) promptCustomResolutionDialog {
    UIAlertController *alertController = [UIAlertController alertControllerWithTitle:@"Enter Custom Resolution" message:nil preferredStyle:UIAlertControllerStyleAlert];

    [alertController addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.placeholder = @"Video Width";
        textField.clearButtonMode = UITextFieldViewModeWhileEditing;
        textField.keyboardType = UIKeyboardTypeNumberPad;
        
        if (self->_resolutionTable[RESOLUTION_TABLE_CUSTOM_INDEX].width == 0) {
            textField.text = @"";
        }
        else {
            textField.text = [NSString stringWithFormat:@"%d", (int) self->_resolutionTable[RESOLUTION_TABLE_CUSTOM_INDEX].width];
        }
    }];

    [alertController addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.placeholder = @"Video Height";
        textField.clearButtonMode = UITextFieldViewModeWhileEditing;
        textField.keyboardType = UIKeyboardTypeNumberPad;
        
        if (self->_resolutionTable[RESOLUTION_TABLE_CUSTOM_INDEX].height == 0) {
            textField.text = @"";
        }
        else {
            textField.text = [NSString stringWithFormat:@"%d", (int) self->_resolutionTable[RESOLUTION_TABLE_CUSTOM_INDEX].height];
        }
    }];

    [alertController addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSArray * textfields = alertController.textFields;
        UITextField *widthField = textfields[0];
        UITextField *heightField = textfields[1];
        
        long width = [widthField.text integerValue];
        long height = [heightField.text integerValue];
        if (width <= 0 || height <= 0) {
            // Restore the previous selection
            [self.resolutionSelector setSelectedSegmentIndex:self->_lastSelectedResolutionIndex];
            return;
        }
        
        // H.264 maximum
        int maxResolutionDimension = 4096;
        if (VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC)) {
            // HEVC maximum
            maxResolutionDimension = 8192;
        }
        
        // Cap to maximum valid dimensions
        width = MIN(width, maxResolutionDimension);
        height = MIN(height, maxResolutionDimension);
        
        // Cap to minimum valid dimensions
        width = MAX(width, 256);
        height = MAX(height, 256);

        // Video encoders require even dimensions
        width &= ~1;
        height &= ~1;

        self->_resolutionTable[RESOLUTION_TABLE_CUSTOM_INDEX] = CGSizeMake(width, height);
        [self updateBitrate];
        [self updateResolutionDisplayViewText];
        self->_lastSelectedResolutionIndex = [self.resolutionSelector selectedSegmentIndex];
        
        UIAlertController *alertController = [UIAlertController alertControllerWithTitle:@"Custom Resolution Selected" message: @"Custom resolutions are not officially supported by GeForce Experience, so it will not set your host display resolution. You will need to set it manually while in game.\n\nResolutions that are not supported by your client or host PC may cause streaming errors." preferredStyle:UIAlertControllerStyleAlert];
        [alertController addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alertController animated:YES completion:nil];
    }]];

    [alertController addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) {
        // Restore the previous selection
        [self.resolutionSelector setSelectedSegmentIndex:self->_lastSelectedResolutionIndex];
    }]];

    [self presentViewController:alertController animated:YES completion:nil];
}

- (void)resolutionDisplayViewTapped:(UITapGestureRecognizer *)sender {
    NSURL *url = [NSURL URLWithString:@"https://moonlight-stream.org/custom-resolution"];
    if ([[UIApplication sharedApplication] canOpenURL:url]) {
        [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
    }
}

- (void) updateResolutionDisplayViewText {
    NSInteger width = [self getChosenStreamWidth];
    NSInteger height = [self getChosenStreamHeight];
    CGFloat viewFrameWidth = self.resolutionDisplayView.frame.size.width;
    CGFloat viewFrameHeight = self.resolutionDisplayView.frame.size.height;
    CGFloat padding = 10;
    CGFloat fontSize = [UIFont smallSystemFontSize];
    
    for (UIView *subview in self.resolutionDisplayView.subviews) {
        [subview removeFromSuperview];
    }
    UILabel *label1 = [[UILabel alloc] init];
    label1.text = @"Set PC/Game resolution: ";
    label1.font = [UIFont systemFontOfSize:fontSize];
    [label1 sizeToFit];
    label1.frame = CGRectMake(padding, (viewFrameHeight - label1.frame.size.height) / 2, label1.frame.size.width, label1.frame.size.height);

    UILabel *label2 = [[UILabel alloc] init];
    label2.text = [NSString stringWithFormat:@"%ld x %ld", (long)width, (long)height];
    [label2 sizeToFit];
    label2.frame = CGRectMake(viewFrameWidth - label2.frame.size.width - padding, (viewFrameHeight - label2.frame.size.height) / 2, label2.frame.size.width, label2.frame.size.height);

    [self.resolutionDisplayView addSubview:label1];
    [self.resolutionDisplayView addSubview:label2];
}

- (void) bitrateSliderMoved {
    assert(self.bitrateSlider.value < (sizeof(bitrateTable) / sizeof(*bitrateTable)));
    _bitrate = bitrateTable[(int)self.bitrateSlider.value];
    [self updateBitrateText];
}

- (void) updateBitrateText {
    // Display bitrate in Mbps
    [self.bitrateLabel setText:[NSString stringWithFormat:bitrateFormat, _bitrate / 1000.]];
}

- (NSInteger) getChosenFrameRate {
    switch ([self.framerateSelector selectedSegmentIndex]) {
        case 0:
            return 30;
        case 1:
            return 60;
        case 2:
            return 120;
        default:
            abort();
    }
}

- (uint32_t) getChosenCodecPreference {
    // Auto is always the last segment
    if (self.codecSelector.selectedSegmentIndex == self.codecSelector.numberOfSegments - 1) {
        return CODEC_PREF_AUTO;
    }
    else {
        switch (self.codecSelector.selectedSegmentIndex) {
            case 0:
                return CODEC_PREF_H264;
                
            case 1:
                return CODEC_PREF_HEVC;
                
            case 2:
                return CODEC_PREF_AV1;
                
            default:
                abort();
        }
    }
}

- (NSInteger) getChosenStreamHeight {
    // because the 4k resolution can be removed
    BOOL lastSegmentSelected = [self.resolutionSelector selectedSegmentIndex] + 1 == [self.resolutionSelector numberOfSegments];
    if (lastSegmentSelected) {
        return _resolutionTable[RESOLUTION_TABLE_CUSTOM_INDEX].height;
    }

    return _resolutionTable[[self.resolutionSelector selectedSegmentIndex]].height;
}

- (NSInteger) getChosenStreamWidth {
    // because the 4k resolution can be removed
    BOOL lastSegmentSelected = [self.resolutionSelector selectedSegmentIndex] + 1 == [self.resolutionSelector numberOfSegments];
    if (lastSegmentSelected) {
        return _resolutionTable[RESOLUTION_TABLE_CUSTOM_INDEX].width;
    }

    return _resolutionTable[[self.resolutionSelector selectedSegmentIndex]].width;
}

- (void) saveSettings {
    DataManager* dataMan = [[DataManager alloc] init];
    NSInteger framerate = [self getChosenFrameRate];
    NSInteger height = [self getChosenStreamHeight];
    NSInteger width = [self getChosenStreamWidth];

    // Track whether the user chose a dynamic display-matching mode so it follows
    // whichever display the stream starts on without overwriting width/height
    ResolutionMode resolutionMode = RESOLUTION_MODE_FIXED;
    NSInteger selectedResolution = [self.resolutionSelector selectedSegmentIndex];
    BOOL lastSegmentSelected = selectedResolution + 1 == [self.resolutionSelector numberOfSegments];
    if (!lastSegmentSelected && selectedResolution == RESOLUTION_TABLE_SAFE_AREA_INDEX) {
        resolutionMode = RESOLUTION_MODE_SAFE_AREA;
    }
    else if (!lastSegmentSelected && selectedResolution == RESOLUTION_TABLE_FULL_INDEX) {
        resolutionMode = RESOLUTION_MODE_FULL;
    }

    NSInteger onscreenControls = [self.onscreenControlSelector selectedSegmentIndex];
    BOOL optimizeGames = [self.optimizeSettingsSelector selectedSegmentIndex] == 1;
    BOOL multiController = [self.multiControllerSelector selectedSegmentIndex] == 1;
    BOOL swapABXYButtons = [self.swapABXYButtonsSelector selectedSegmentIndex] == 1;
    BOOL audioOnPC = [self.audioOnPCSelector selectedSegmentIndex] == 1;
    uint32_t preferredCodec = [self getChosenCodecPreference];
    BOOL useFramePacing = [self.framePacingSelector selectedSegmentIndex] == 1;
    BOOL absoluteTouchMode = [self.touchModeSelector selectedSegmentIndex] == 1;
    BOOL statsOverlay = [self.statsOverlaySelector selectedSegmentIndex] == 1;
    BOOL enableHdr = [self.hdrSelector selectedSegmentIndex] == 1;
    uint32_t videoScalingMode = (uint32_t)[self.videoScalingSelector selectedSegmentIndex];
    [dataMan saveSettingsWithBitrate:_bitrate
                           framerate:framerate
                              height:height
                               width:width
                      resolutionMode:resolutionMode
                         audioConfig:2 // Stereo
                    onscreenControls:onscreenControls
                       optimizeGames:optimizeGames
                     multiController:multiController
                     swapABXYButtons:swapABXYButtons
                           audioOnPC:audioOnPC
                      preferredCodec:preferredCodec
                      useFramePacing:useFramePacing
                           enableHdr:enableHdr
                   absoluteTouchMode:absoluteTouchMode
                        statsOverlay:statsOverlay
                    videoScalingMode:videoScalingMode];
}

- (void)didReceiveMemoryWarning {
    [super didReceiveMemoryWarning];
    // Dispose of any resources that can be recreated.
}


#pragma mark - Navigation

- (void)prepareForSegue:(UIStoryboardSegue *)segue sender:(id)sender {
}


@end
