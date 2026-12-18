//
//  DeviceStatusView.h
//  Moonlight
//
//  This device's clock, battery and connection, shown over the stream, where iOS's
//  own status bar is hidden.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, MLDeviceStatusMode) {
    MLDeviceStatusModeOff = 0,
    // A strip above the picture
    MLDeviceStatusModePinned,
    // A small pill over the picture that can be dragged anywhere
    MLDeviceStatusModeFloating,
    MLDeviceStatusModeCount
};

@interface MLDeviceStatusView : UIView

- (instancetype)initWithMode:(MLDeviceStatusMode)mode;

@property (nonatomic, readonly) MLDeviceStatusMode mode;
// Only in floating mode
@property (nonatomic, readonly, nullable) UIPanGestureRecognizer* dragRecognizer;
// Reads the settings and the current values again
- (void)refresh;

// Height of the strip, below the safe area
+ (CGFloat)pinnedHeight;

// User preferences
@property (class, nonatomic) MLDeviceStatusMode preferredMode;
@property (class, nonatomic) BOOL showsClock;
@property (class, nonatomic) BOOL showsBattery;
@property (class, nonatomic) BOOL showsConnection;
@property (class, nonatomic) BOOL showsDelay;
+ (NSString*)nameForMode:(MLDeviceStatusMode)mode;

@end

NS_ASSUME_NONNULL_END
