//
//  Tailnet.h
//  Moonlight
//
//  Built-in Tailscale: reaches PCs on the user's tailnet without the Tailscale app.
//  The networking itself is in the tailnet folder (Go).
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Posted on the main thread when the status may have changed
extern NSString* const MLTailnetChangedNotification;

typedef NS_ENUM(NSInteger, MLTailnetState) {
    MLTailnetStateOff,
    MLTailnetStateConnecting,
    MLTailnetStateNeedsSignIn,
    // Signed in, but an admin of the tailnet has to approve this device
    MLTailnetStateNeedsApproval,
    MLTailnetStateConnected,
    MLTailnetStateFailed,
};

@interface MLTailnetPeer : NSObject
@property (nonatomic, readonly) NSString* name;
@property (nonatomic, readonly) NSString* address;
@property (nonatomic, readonly) NSString* os;
@property (nonatomic, readonly) BOOL online;
@end

@interface MLTailnet : NSObject

// The user's choice, kept between launches. Setting it connects or disconnects.
@property (class, nonatomic) BOOL enabled;

@property (class, nonatomic, readonly) MLTailnetState state;
@property (class, nonatomic, readonly, nullable) NSURL* signInURL;
@property (class, nonatomic, readonly, nullable) NSString* networkName;
@property (class, nonatomic, readonly, nullable) NSString* address;
@property (class, nonatomic, readonly, nullable) NSString* errorMessage;
@property (class, nonatomic, readonly) NSArray<MLTailnetPeer*>* peers;

// Call at launch
+ (void)start;
// Call when the app comes back from the background, before anything connects
+ (void)returnedFromBackground;
+ (void)refresh;
+ (void)signOut;

// Whether connections to this address go through the built-in Tailscale
+ (BOOL)handlesAddress:(NSString*)address;
// A port on 127.0.0.1 that leads to a TCP port of a PC, or 0 if that failed
+ (unsigned short)localPortForAddress:(NSString*)address port:(unsigned short)port;
// Opens the fixed ports a stream uses, which stay open for the next stream.
// httpPort is Sunshine's base port.
+ (BOOL)openStreamToAddress:(NSString*)address httpPort:(unsigned short)httpPort;
// Whether Sunshine answers at this address. Blocks for up to a few seconds.
+ (BOOL)isSunshineAtAddress:(NSString*)address;

@end

NS_ASSUME_NONNULL_END
