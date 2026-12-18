//
//  KeyboardSupport.h
//  Moonlight
//
//  Created by Diego Waxemberg on 8/25/18.
//  Copyright © 2018 Moonlight Game Streaming Project. All rights reserved.
//

#import <Foundation/Foundation.h>

@interface KeyboardSupport : NSObject

struct KeyEvent {
    u_short keycode;
    u_short modifierKeycode;
    u_char modifier;
};

+ (BOOL)sendKeyEventForPress:(UIPress*)press down:(BOOL)down;
+ (BOOL)sendKeyEvent:(UIKey*)key down:(BOOL)down;
+ (struct KeyEvent) translateKeyEvent:(unichar) inputChar withModifierFlags:(UIKeyModifierFlags)modifierFlags;

// Input capture: while captured (the default during a stream), the keyboard and
// mouse go to the host. Ctrl+Option+Shift+Z toggles it, Ctrl+Option+Shift+Q
// asks to end the stream.
+ (BOOL)inputCaptured;
+ (void)setInputCaptured:(BOOL)captured;
// Fresh state for a new stream: captured, nothing held
+ (void)resetForNewStream;
+ (void)streamEnded;
// Whether a stream is running and has the keyboard
+ (BOOL)streamOwnsKeyboard;
// Tap a key (Win32 VK code) with modifiers on the host
+ (void)tapKey:(short)vk ctrl:(BOOL)ctrl alt:(BOOL)alt shift:(BOOL)shift win:(BOOL)win;
// Release every key and mouse button this app holds down on the host
+ (void)releaseAllKeys;

// Mac shortcuts as Windows shortcuts (Cmd works as Ctrl, Cmd+Tab is Alt+Tab, ...)
@property (class, nonatomic) BOOL macShortcuts;

#if !TARGET_OS_TV
// Key commands that claim system shortcuts (Cmd+Space, Cmd+Tab, ...) while captured
+ (NSArray<UIKeyCommand*>*)priorityKeyCommandsWithAction:(SEL)action;
+ (void)handleKeyCommand:(UIKeyCommand*)command;
#endif

@end

extern NSString* const MLInputCaptureChangedNotification;
extern NSString* const MLInputQuitRequestedNotification;
