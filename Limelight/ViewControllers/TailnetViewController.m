//
//  TailnetViewController.m
//  Moonlight
//

#import "TailnetViewController.h"
#import "Tailnet.h"
#import "../Utility/MLTheme.h"

#import <SafariServices/SafariServices.h>

typedef NS_ENUM(NSInteger, MLTailnetSection) {
    MLTailnetSectionSwitch,
    MLTailnetSectionStatus,
    MLTailnetSectionPCs,
    MLTailnetSectionSignOut,
};

@implementation TailnetViewController {
    NSArray<NSNumber*>* _sections;
    NSArray<MLTailnetPeer*>* _pcs;
    NSMutableSet<NSString*>* _adding;
    NSMutableSet<NSString*>* _added;
    SFSafariViewController* _signInPage;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    self.title = @"Tailscale";
    _adding = [NSMutableSet set];
    _added = [NSMutableSet set];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = MLBackgroundColor();
    self.tableView.tintColor = MLAccentColor();
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(tailnetChanged) name:MLTailnetChangedNotification object:nil];
    [self reload];
    [MLTailnet refresh];
}

- (void)tailnetChanged {
    if (_signInPage != nil && MLTailnet.state != MLTailnetStateNeedsSignIn) {
        [_signInPage dismissViewControllerAnimated:YES completion:nil];
        _signInPage = nil;
    }
    [self reload];
}

- (void)reload {
    NSMutableArray* sections = [NSMutableArray arrayWithObject:@(MLTailnetSectionSwitch)];
    _pcs = @[];
    MLTailnetState state = MLTailnet.state;
    if (state != MLTailnetStateOff) {
        [sections addObject:@(MLTailnetSectionStatus)];
    }
    if (state == MLTailnetStateConnected) {
        if (_addPC != nil) {
            // Sunshine runs on computers, not on phones and tablets
            _pcs = [MLTailnet.peers filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(MLTailnetPeer* peer, NSDictionary* bindings) {
                return peer.online && [@[@"windows", @"linux", @"macOS"] containsObject:peer.os];
            }]];
            [sections addObject:@(MLTailnetSectionPCs)];
        }
        [sections addObject:@(MLTailnetSectionSignOut)];
    }
    _sections = sections;
    [self.tableView reloadData];
}

- (void)switchChanged:(UISwitch*)sender {
    MLHapticSelection();
    MLTailnet.enabled = sender.on;
    [self performSelector:@selector(reload) withObject:nil afterDelay:0.25];
}

- (void)signIn {
    NSURL* url = MLTailnet.signInURL;
    if (url == nil || self.presentedViewController != nil) {
        return;
    }
    _signInPage = [[SFSafariViewController alloc] initWithURL:url];
    [self presentViewController:_signInPage animated:YES completion:nil];
}

- (void)addPCAtIndex:(NSInteger)index {
    MLTailnetPeer* pc = _pcs[index];
    if ([_adding containsObject:pc.address] || [_added containsObject:pc.address]) {
        return;
    }
    [_adding addObject:pc.address];
    [self reload];

    MLAddPCHandler addPC = _addPC;
    void (^finish)(NSString*) = ^(NSString* error) {
        [self->_adding removeObject:pc.address];
        if (error == nil) {
            [self->_added addObject:pc.address];
            MLHapticTap();
        }
        else {
            UIAlertController* alert = [UIAlertController alertControllerWithTitle:[@"Couldn't add " stringByAppendingString:pc.name] message:error preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
        }
        [self reload];
    };
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        BOOL answers = [MLTailnet isSunshineAtAddress:pc.address];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (answers) {
                addPC(pc.address, finish);
            }
            else {
                finish(@"Sunshine isn't answering on this computer. Check that it's installed and running, and that your tailnet's access rules allow it.");
            }
        });
    });
}

- (void)signOut {
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:@"Sign out of Tailscale?"
                                                                   message:@"Sunward can then only reach PCs on your network, or through the Tailscale app."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Sign Out" style:UIAlertActionStyleDestructive handler:^(UIAlertAction* action) {
        [MLTailnet signOut];
        [self->_added removeAllObjects];
        [self reload];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return _sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch ([_sections[section] integerValue]) {
        case MLTailnetSectionStatus: return MLTailnet.state == MLTailnetStateNeedsSignIn ? 2 : 1;
        case MLTailnetSectionPCs: return MAX(1, (NSInteger)_pcs.count);
        default: return 1;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return [_sections[section] integerValue] == MLTailnetSectionPCs ? @"Computers on your tailnet" : nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    switch ([_sections[section] integerValue]) {
        case MLTailnetSectionSwitch:
            return @"Reach your PC from anywhere, without the Tailscale app. Sunward joins your tailnet as a device of its own. If the Tailscale app is already connected, Sunward uses that instead.";
        case MLTailnetSectionPCs:
            return @"Tap a computer to add it to Sunward. Sunshine must be running on it.";
        default:
            return nil;
    }
}

- (void)fillStatus:(UIListContentConfiguration*)content {
    content.secondaryText = nil;
    switch (MLTailnet.state) {
        case MLTailnetStateConnected:
            content.text = @"Connected";
            content.secondaryText = [[@[MLTailnet.networkName ?: @"", MLTailnet.address ?: @""] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]] componentsJoinedByString:@" · "];
            content.image = [UIImage systemImageNamed:@"checkmark.circle.fill"];
            content.imageProperties.tintColor = MLOnlineColor();
            break;
        case MLTailnetStateNeedsSignIn:
            content.text = @"Not signed in";
            content.image = [UIImage systemImageNamed:@"person.crop.circle.badge.questionmark"];
            content.imageProperties.tintColor = MLWarningColor();
            break;
        case MLTailnetStateNeedsApproval:
            content.text = @"Waiting for approval";
            content.secondaryText = @"An admin of your tailnet has to approve this device.";
            content.image = [UIImage systemImageNamed:@"hourglass"];
            content.imageProperties.tintColor = MLWarningColor();
            break;
        case MLTailnetStateFailed:
            content.text = @"Tailscale couldn't start";
            content.secondaryText = MLTailnet.errorMessage;
            content.image = [UIImage systemImageNamed:@"exclamationmark.triangle.fill"];
            content.imageProperties.tintColor = MLErrorColor();
            break;
        default:
            content.text = @"Connecting…";
            content.image = [UIImage systemImageNamed:@"ellipsis.circle"];
            content.imageProperties.tintColor = MLMutedTextColor();
            break;
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell* cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.backgroundColor = MLCardColor();
    UIListContentConfiguration* content = [UIListContentConfiguration subtitleCellConfiguration];
    content.textProperties.color = MLTextColor();
    content.secondaryTextProperties.color = MLSecondaryTextColor();
    content.imageProperties.tintColor = MLSecondaryTextColor();

    switch ([_sections[indexPath.section] integerValue]) {
        case MLTailnetSectionSwitch: {
            content.text = @"Connect with Tailscale";
            content.image = [UIImage systemImageNamed:@"network"];
            UISwitch* toggle = [[UISwitch alloc] init];
            toggle.on = MLTailnet.enabled;
            toggle.onTintColor = MLAccentColor();
            toggle.accessibilityLabel = content.text;
            [toggle addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            break;
        }
        case MLTailnetSectionStatus:
            if (indexPath.row == 1) {
                content.text = @"Sign in";
                content.textProperties.color = MLAccentColor();
                content.image = [UIImage systemImageNamed:@"arrow.right.circle"];
            }
            else {
                [self fillStatus:content];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
            }
            break;
        case MLTailnetSectionPCs: {
            if (_pcs.count == 0) {
                content.text = @"No computers are online";
                content.textProperties.color = MLMutedTextColor();
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                break;
            }
            MLTailnetPeer* pc = _pcs[indexPath.row];
            content.text = pc.name;
            content.secondaryText = pc.address;
            content.image = [UIImage systemImageNamed:@"desktopcomputer"];
            if ([_adding containsObject:pc.address]) {
                UIActivityIndicatorView* spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
                [spinner startAnimating];
                cell.accessoryView = spinner;
            }
            else {
                BOOL added = [_added containsObject:pc.address];
                UIImageView* symbol = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:added ? @"checkmark" : @"plus.circle"]];
                symbol.tintColor = added ? MLOnlineColor() : MLAccentColor();
                cell.accessoryView = symbol;
                cell.accessibilityValue = added ? @"Added" : nil;
            }
            break;
        }
        case MLTailnetSectionSignOut:
            content.text = @"Sign Out";
            content.textProperties.color = MLErrorColor();
            content.textProperties.alignment = UIListContentTextAlignmentCenter;
            break;
    }
    cell.contentConfiguration = content;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    switch ([_sections[indexPath.section] integerValue]) {
        case MLTailnetSectionStatus:
            if (indexPath.row == 1) {
                [self signIn];
            }
            break;
        case MLTailnetSectionPCs:
            if (indexPath.row < (NSInteger)_pcs.count) {
                [self addPCAtIndex:indexPath.row];
            }
            break;
        case MLTailnetSectionSignOut:
            [self signOut];
            break;
        default:
            break;
    }
}

@end
