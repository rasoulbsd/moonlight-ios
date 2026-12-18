//
//  TailnetViewController.h
//  Moonlight
//
//  Settings page for the built-in Tailscale.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Adds a PC to the main screen. completion is called on the main thread.
typedef void (^MLAddPCHandler)(NSString* address, void (^completion)(NSString* _Nullable error));

@interface TailnetViewController : UITableViewController

// Without it, the PCs of the tailnet are not offered
@property (nonatomic, copy, nullable) MLAddPCHandler addPC;

@end

NS_ASSUME_NONNULL_END
