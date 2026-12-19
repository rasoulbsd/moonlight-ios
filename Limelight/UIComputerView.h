//
//  UIComputerView.h
//  Moonlight
//
//  Created by Diego Waxemberg on 10/22/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import <UIKit/UIKit.h>
#import "TemporaryHost.h"

@protocol HostCallback <NSObject>

- (void) hostClicked:(TemporaryHost*)host view:(UIView*)view;
- (void) hostLongClicked:(TemporaryHost*)host view:(UIView*)view;
- (void) addHostClicked;

@end

#if !TARGET_OS_TV
// How high the sun stands over the horizon
typedef NS_ENUM(NSInteger, MLSunPosition) {
    MLSunBelow,     // the PC is offline
    MLSunOnLine,    // checking, or not paired yet
    MLSunUp,        // online
    MLSunHigh,      // an app is running
};

// The PC as a monitor showing a dawn horizon, the same drawing as in the web app
@interface MLPCSceneView : UIView
- (instancetype) initWithWidth:(CGFloat)width;
- (void) setSun:(MLSunPosition)position animated:(BOOL)animated;
@end

@interface UIComputerView : UIButton <UIContextMenuInteractionDelegate>
#else
@interface UIComputerView : UIButton
#endif

- (id) initWithComputer:(TemporaryHost*)host andCallback:(id<HostCallback>)callback;
- (id) initForAddWithCallback:(id<HostCallback>)callback;
#if !TARGET_OS_TV
+ (CGSize) cardSize;
#endif

@end
