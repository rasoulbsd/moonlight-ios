//
//  PictureInPicture.m
//  Moonlight
//

#import "PictureInPicture.h"

#if !TARGET_OS_TV

@import AVKit;

@implementation MLAppSwitching

static NSString* const kModeKey = @"ml.background.mode";
static NSString* const kMutesKey = @"ml.background.mutes";
static NSString* const kMinutesKey = @"ml.background.minutes";

+ (MLAppSwitchMode)mode {
    NSInteger mode = [[NSUserDefaults standardUserDefaults] integerForKey:kModeKey];
    return mode >= 0 && mode < MLAppSwitchModeCount ? (MLAppSwitchMode)mode : MLAppSwitchModeWindow;
}
+ (void)setMode:(MLAppSwitchMode)mode { [[NSUserDefaults standardUserDefaults] setInteger:mode forKey:kModeKey]; }
+ (BOOL)mutes { return [[NSUserDefaults standardUserDefaults] boolForKey:kMutesKey]; }
+ (void)setMutes:(BOOL)mutes { [[NSUserDefaults standardUserDefaults] setBool:mutes forKey:kMutesKey]; }
+ (NSInteger)minutes {
    NSNumber* minutes = [[NSUserDefaults standardUserDefaults] objectForKey:kMinutesKey];
    return minutes != nil ? MAX(0, minutes.integerValue) : 30;
}
+ (void)setMinutes:(NSInteger)minutes { [[NSUserDefaults standardUserDefaults] setInteger:minutes forKey:kMinutesKey]; }

+ (NSString*)nameForMode:(MLAppSwitchMode)mode {
    switch (mode) {
        case MLAppSwitchModeKeep: return @"Keep running";
        case MLAppSwitchModeEnd: return @"End the stream";
        default: return @"Small window";
    }
}

+ (NSString*)nameForMinutes:(NSInteger)minutes {
    return minutes == 0 ? @"Never" : minutes == 60 ? @"1 hour" : [NSString stringWithFormat:@"%ld minutes", (long)minutes];
}

@end

@interface MLPictureInPicture () <AVPictureInPictureControllerDelegate, AVPictureInPictureSampleBufferPlaybackDelegate>
@end

@implementation MLPictureInPicture {
    AVPictureInPictureController* _controller;
    // Asked for by the user, rather than opened by switching apps
    BOOL _wanted;
}

+ (BOOL)supported {
    return [AVPictureInPictureController isPictureInPictureSupported];
}

- (void)setLayer:(AVSampleBufferDisplayLayer*)layer {
    _layer = layer;
    [self updateController];
}

- (void)setAutomatic:(BOOL)automatic {
    _automatic = automatic;
    [self updateController];
}

// iOS opens the window for video that fills the screen even if it's told not to start
// automatically, so the controller only exists when the window is wanted
- (void)updateController {
    if (_layer == nil || ![MLPictureInPicture supported] || !(_automatic || _wanted || _active)) {
        [_controller stopPictureInPicture];
        _controller = nil;
        return;
    }
    if (_controller == nil || _controller.contentSource.sampleBufferDisplayLayer != _layer) {
        AVPictureInPictureControllerContentSource* source = [[AVPictureInPictureControllerContentSource alloc] initWithSampleBufferDisplayLayer:_layer playbackDelegate:self];
        if (_controller == nil) {
            _controller = [[AVPictureInPictureController alloc] initWithContentSource:source];
            _controller.delegate = self;
            // It's live: no skipping back and forth
            _controller.requiresLinearPlayback = YES;
        }
        else {
            _controller.contentSource = source;
        }
    }
    _controller.canStartPictureInPictureAutomaticallyFromInline = _automatic;
}

- (void)start {
    _wanted = YES;
    [self updateController];
    [self startWhenPossible:8];
}

// A new controller needs a moment before it can start
- (void)startWhenPossible:(int)tries {
    if (!_wanted || _active) {
        return;
    }
    if (tries > 0) {
        // Starting too early can be ignored without an error, so check again
        if (_controller.pictureInPicturePossible) {
            [_controller startPictureInPicture];
        }
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 2), dispatch_get_main_queue(), ^{
            [weakSelf startWhenPossible:tries - 1];
        });
    }
    else {
        Log(LOG_W, @"Picture in Picture isn't possible now");
        [self ended];
    }
}

- (void)ended {
    _wanted = NO;
    [self setActive:NO];
    [self updateController];
}

- (void)stop {
    _wanted = NO;
    [_controller stopPictureInPicture];
}

- (void)setActive:(BOOL)active {
    if (active != _active) {
        _active = active;
        Log(LOG_I, @"Picture in Picture %@", active ? @"on" : @"off");
        if (_changed != nil) {
            _changed(active);
        }
    }
}

#pragma mark Window

- (void)pictureInPictureControllerWillStartPictureInPicture:(AVPictureInPictureController *)controller {
    [self setActive:YES];
}

- (void)pictureInPictureController:(AVPictureInPictureController *)controller failedToStartPictureInPictureWithError:(NSError *)error {
    Log(LOG_E, @"Picture in Picture failed: %@", error);
    [self ended];
}

- (void)pictureInPictureControllerDidStopPictureInPicture:(AVPictureInPictureController *)controller {
    [self ended];
}

- (void)pictureInPictureController:(AVPictureInPictureController *)controller restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:(void (^)(BOOL))completionHandler {
    // The stream's screen is still there
    completionHandler(YES);
}

#pragma mark Playback: always live, never paused

- (void)pictureInPictureController:(AVPictureInPictureController *)controller setPlaying:(BOOL)playing {
}

- (CMTimeRange)pictureInPictureControllerTimeRangeForPlayback:(AVPictureInPictureController *)controller {
    return CMTimeRangeMake(kCMTimeNegativeInfinity, kCMTimePositiveInfinity);
}

- (BOOL)pictureInPictureControllerIsPlaybackPaused:(AVPictureInPictureController *)controller {
    return NO;
}

- (void)pictureInPictureController:(AVPictureInPictureController *)controller didTransitionToRenderSize:(CMVideoDimensions)newRenderSize {
}

- (void)pictureInPictureController:(AVPictureInPictureController *)controller skipByInterval:(CMTime)skipInterval completionHandler:(void (^)(void))completionHandler {
    completionHandler();
}

@end

#endif
