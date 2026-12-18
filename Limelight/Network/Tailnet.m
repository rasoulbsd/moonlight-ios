//
//  Tailnet.m
//  Moonlight
//

#import "Tailnet.h"

#import <UIKit/UIKit.h>
#import <SunwardTailnet.h>

#include <arpa/inet.h>
#include <ifaddrs.h>
#include <net/if.h>

NSString* const MLTailnetChangedNotification = @"MLTailnetChangedNotification";

static NSString* const kEnabledKey = @"ml.tailnet.enabled";

@implementation MLTailnetPeer

- (instancetype)initWithDictionary:(NSDictionary*)peer {
    self = [super init];
    _name = peer[@"name"] ?: @"";
    _address = peer[@"ip"] ?: @"";
    _os = peer[@"os"] ?: @"";
    _online = [peer[@"online"] boolValue];
    return self;
}

@end

@implementation MLTailnet

static NSDictionary* sStatus;
static NSString* sStartError;
static BOOL sStarted;
static NSTimer* sTimer;

// Starting, stopping and asking for the status can block, so they take turns here
+ (dispatch_queue_t)queue {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("sunward.tailnet", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

+ (BOOL)enabled {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kEnabledKey];
}

+ (void)setEnabled:(BOOL)enabled {
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:kEnabledKey];
    if (enabled) {
        [self start];
    }
    else {
        dispatch_async([self queue], ^{
            SunwardTailnetStop();
            sStarted = NO;
            [self publishStatus:nil error:nil];
        });
    }
}

+ (void)start {
    if (!self.enabled) {
        return;
    }
    NSString* hostname = [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad ? @"sunward-ipad" : @"sunward-iphone";
    dispatch_async([self queue], ^{
        if (sStarted) {
            return;
        }
        // The sign-in belongs to this device: keep it out of backups
        NSURL* support = [[NSFileManager defaultManager] URLForDirectory:NSApplicationSupportDirectory inDomain:NSUserDomainMask appropriateForURL:nil create:YES error:nil];
        NSURL* folder = [support URLByAppendingPathComponent:@"Tailscale" isDirectory:YES];
        [[NSFileManager defaultManager] createDirectoryAtURL:folder withIntermediateDirectories:YES
                                                  attributes:@{ NSFileProtectionKey: NSFileProtectionCompleteUntilFirstUserAuthentication } error:nil];
        [folder setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];

        char* error = SunwardTailnetStart((char*)folder.fileSystemRepresentation, (char*)hostname.UTF8String);
        NSString* message = error != NULL ? @(error) : nil;
        free(error);
        sStarted = message == nil;
        Log(LOG_I, @"Tailscale started: %@", message ?: @"OK");
        [self publishStatus:nil error:message];
    });
    [self refresh];
}

+ (void)publishStatus:(NSDictionary*)status error:(NSString*)error {
    dispatch_async(dispatch_get_main_queue(), ^{
        BOOL changed = !(status == sStatus || [status isEqualToDictionary:sStatus]) || !(error == sStartError || [error isEqualToString:sStartError]);
        sStatus = status;
        sStartError = error;
        if (changed) {
            [[NSNotificationCenter defaultCenter] postNotificationName:MLTailnetChangedNotification object:nil];
        }
        [self scheduleRefresh];
    });
}

// Look often while something is about to change, and rarely once connected
+ (void)scheduleRefresh {
    [sTimer invalidate];
    sTimer = nil;
    if (!self.enabled || sStartError != nil) {
        return;
    }
    sTimer = [NSTimer scheduledTimerWithTimeInterval:self.state == MLTailnetStateConnected ? 15 : 1 repeats:NO block:^(NSTimer* timer) {
        [self refresh];
    }];
}

+ (void)refresh {
    dispatch_async([self queue], ^{
        if (!sStarted) {
            return;
        }
        char* json = SunwardTailnetStatus();
        NSData* data = [NSData dataWithBytes:json length:strlen(json)];
        free(json);
        NSDictionary* status = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        [self publishStatus:status error:nil];
    });
}

+ (void)returnedFromBackground {
    // iOS can close listening sockets while the app is suspended. They're opened
    // again when they're needed. A stream doesn't survive the background either.
    SunwardTailnetCloseForwards();
    [self start];
}

+ (void)signOut {
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:kEnabledKey];
    dispatch_async([self queue], ^{
        SunwardTailnetSignOut();
        sStarted = NO;
        [self publishStatus:nil error:nil];
    });
}

#pragma mark Status

+ (MLTailnetState)state {
    if (!self.enabled) {
        return MLTailnetStateOff;
    }
    if (sStartError != nil) {
        return MLTailnetStateFailed;
    }
    NSString* state = sStatus[@"state"];
    if ([state isEqualToString:@"Running"]) {
        return MLTailnetStateConnected;
    }
    if ([state isEqualToString:@"NeedsMachineAuth"]) {
        return MLTailnetStateNeedsApproval;
    }
    return self.signInURL != nil ? MLTailnetStateNeedsSignIn : MLTailnetStateConnecting;
}

+ (NSString*)stringForKey:(NSString*)key {
    NSString* value = sStatus[key];
    return value.length > 0 ? value : nil;
}

+ (NSURL*)signInURL {
    NSString* url = [self stringForKey:@"authURL"];
    return url != nil ? [NSURL URLWithString:url] : nil;
}

+ (NSString*)networkName { return [self stringForKey:@"tailnet"]; }
+ (NSString*)address { return [self stringForKey:@"ip"]; }
+ (NSString*)errorMessage { return sStartError ?: [self stringForKey:@"error"]; }

+ (NSArray<MLTailnetPeer*>*)peers {
    NSMutableArray* peers = [NSMutableArray array];
    for (NSDictionary* peer in sStatus[@"peers"]) {
        [peers addObject:[[MLTailnetPeer alloc] initWithDictionary:peer]];
    }
    return peers;
}

#pragma mark Connections

// Tailscale gives every device an address in 100.64.0.0/10
static BOOL MLIsTailnetAddress(in_addr_t address) {
    return (ntohl(address) & 0xFFC00000) == 0x64400000;
}

// The Tailscale app's VPN is on: ordinary connections already reach the tailnet
+ (BOOL)isTailscaleAppConnected {
    BOOL found = NO;
    struct ifaddrs* interfaces = NULL;
    if (getifaddrs(&interfaces) == 0) {
        for (struct ifaddrs* i = interfaces; i != NULL && !found; i = i->ifa_next) {
            found = i->ifa_addr != NULL && i->ifa_addr->sa_family == AF_INET && (i->ifa_flags & IFF_UP) &&
                strncmp(i->ifa_name, "utun", 4) == 0 && MLIsTailnetAddress(((struct sockaddr_in*)i->ifa_addr)->sin_addr.s_addr);
        }
        freeifaddrs(interfaces);
    }
    return found;
}

+ (BOOL)handlesAddress:(NSString*)address {
    struct in_addr parsed;
    return self.enabled && inet_pton(AF_INET, address.UTF8String, &parsed) == 1 && MLIsTailnetAddress(parsed.s_addr) && ![self isTailscaleAppConnected];
}

+ (unsigned short)localPortForAddress:(NSString*)address port:(unsigned short)port {
    int local = SunwardTailnetForward("tcp", (char*)address.UTF8String, port, 0);
    return local > 0 ? (unsigned short)local : 0;
}

+ (BOOL)openStreamToAddress:(NSString*)address httpPort:(unsigned short)httpPort {
    // Sunshine's ports are at fixed distances from its base port
    static const struct { char* network; int offset; } ports[] = {
        { "tcp", 21 }, // RTSP
        { "udp", 9 },  // Video
        { "udp", 10 }, // Control
        { "udp", 11 }, // Audio
    };
    BOOL ok = YES;
    for (int i = 0; i < (int)(sizeof(ports) / sizeof(ports[0])); i++) {
        int port = httpPort + ports[i].offset;
        if (SunwardTailnetForward(ports[i].network, (char*)address.UTF8String, port, port) != port) {
            Log(LOG_E, @"Couldn't open port %d for the stream", port);
            ok = NO;
        }
    }
    return ok;
}

+ (BOOL)isSunshineAtAddress:(NSString*)address {
    return SunwardTailnetReachable((char*)address.UTF8String, 47989, 4000) == 1;
}

@end
