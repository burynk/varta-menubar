#import "VartaAppDelegate.h"
#import "VartaAPIProvider.h"
#import "VartaLocalization.h"
#import "VartaMonitor.h"
#import "VartaNotificationManager.h"
#import "VartaRegionPickerController.h"
#import "VartaStateStore.h"
#import <ServiceManagement/ServiceManagement.h>

@interface VartaAppDelegate ()
@property(nonatomic, strong) NSStatusItem *statusItem;
@property(nonatomic, strong) NSMenu *menu;
@property(nonatomic, strong) NSMenuItem *regionMenuItem;
@property(nonatomic, strong) NSMenuItem *detailMenuItem;
@property(nonatomic, strong) NSMenuItem *typesMenuItem;
@property(nonatomic, strong) NSMenuItem *checkedMenuItem;
@property(nonatomic, strong) NSMenuItem *refreshMenuItem;
@property(nonatomic, strong) NSMenuItem *notificationsMenuItem;
@property(nonatomic, strong) NSMenuItem *soundMenuItem;
@property(nonatomic, strong) NSMenuItem *autostartMenuItem;
@property(nonatomic, strong) VartaAPIProvider *provider;
@property(nonatomic, strong) VartaStateStore *store;
@property(nonatomic, strong) VartaNotificationManager *notifications;
@property(nonatomic, strong) VartaMonitor *monitor;
@property(nonatomic, copy) NSArray<VartaRegion *> *regions;
@property(nonatomic, strong) VartaRegion *selectedRegion;
@property(nonatomic, strong) VartaRegionPickerController *pickerController;
@property(nonatomic, assign) BOOL loadingRegions;
@property(nonatomic, strong) NSTimer *regionsRetryTimer;
@end

@implementation VartaAppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    self.provider = [[VartaAPIProvider alloc] init];
    self.store = [[VartaStateStore alloc] init];
    self.notifications = [[VartaNotificationManager alloc] init];
    self.monitor = [[VartaMonitor alloc] initWithProvider:self.provider store:self.store notifications:self.notifications];
    [self buildMenuBar];
    [self setStatusTitle:VartaString(@"settingUp") symbol:@"hourglass"];

    __weak typeof(self) weakSelf = self;
    self.monitor.updateHandler = ^(VartaAlertSnapshot *snapshot, NSError *error, BOOL isBaseline) {
        (void)isBaseline;
        [weakSelf applySnapshot:snapshot error:error];
    };
    [self loadRegions];
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    (void)notification;
    [self.regionsRetryTimer invalidate];
    [self.monitor stop];
}

- (void)applicationDidBecomeActive:(NSNotification *)notification {
    (void)notification;
    [self refreshNotificationMenu];
}

- (void)buildMenuBar {
    self.statusItem = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    self.menu = [[NSMenu alloc] initWithTitle:VartaString(@"appTitle")];
    self.menu.delegate = self;

    self.regionMenuItem = [[NSMenuItem alloc] initWithTitle:VartaString(@"selectRegion") action:nil keyEquivalent:@""];
    self.regionMenuItem.enabled = NO;
    [self.menu addItem:self.regionMenuItem];
    self.detailMenuItem = [[NSMenuItem alloc] initWithTitle:VartaString(@"checking") action:nil keyEquivalent:@""];
    self.detailMenuItem.enabled = NO;
    [self.menu addItem:self.detailMenuItem];
    self.typesMenuItem = [[NSMenuItem alloc] initWithTitle:@"" action:nil keyEquivalent:@""];
    self.typesMenuItem.enabled = NO;
    self.typesMenuItem.hidden = YES;
    [self.menu addItem:self.typesMenuItem];
    self.checkedMenuItem = [[NSMenuItem alloc] initWithTitle:@"" action:nil keyEquivalent:@""];
    self.checkedMenuItem.enabled = NO;
    [self.menu addItem:self.checkedMenuItem];
    [self.menu addItem:NSMenuItem.separatorItem];

    self.refreshMenuItem = [[NSMenuItem alloc] initWithTitle:VartaString(@"refreshNow") action:@selector(refreshNow) keyEquivalent:@"r"];
    self.refreshMenuItem.target = self;
    [self.menu addItem:self.refreshMenuItem];
    NSMenuItem *changeRegion = [[NSMenuItem alloc] initWithTitle:VartaString(@"changeRegion") action:@selector(showRegionPicker) keyEquivalent:@","];
    changeRegion.target = self;
    [self.menu addItem:changeRegion];
    [self.menu addItem:NSMenuItem.separatorItem];

    self.notificationsMenuItem = [[NSMenuItem alloc] initWithTitle:VartaString(@"enableNotifications") action:@selector(notificationAction) keyEquivalent:@"n"];
    self.notificationsMenuItem.target = self;
    [self.menu addItem:self.notificationsMenuItem];
    self.soundMenuItem = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(toggleSound) keyEquivalent:@""];
    self.soundMenuItem.target = self;
    [self.menu addItem:self.soundMenuItem];
    self.autostartMenuItem = [[NSMenuItem alloc] initWithTitle:VartaString(@"enableAutostart") action:@selector(toggleAutostart) keyEquivalent:@""];
    self.autostartMenuItem.target = self;
    [self.menu addItem:self.autostartMenuItem];
    [self.menu addItem:NSMenuItem.separatorItem];

    NSMenuItem *source = [[NSMenuItem alloc] initWithTitle:VartaString(@"openSource") action:@selector(openSource) keyEquivalent:@""];
    source.target = self;
    [self.menu addItem:source];
    NSMenuItem *about = [[NSMenuItem alloc] initWithTitle:VartaString(@"about") action:@selector(showAbout) keyEquivalent:@""];
    about.target = self;
    [self.menu addItem:about];
    [self.menu addItem:NSMenuItem.separatorItem];
    NSMenuItem *quit = [[NSMenuItem alloc] initWithTitle:VartaString(@"quit") action:@selector(quit) keyEquivalent:@"q"];
    quit.target = self;
    [self.menu addItem:quit];
    self.statusItem.menu = self.menu;
    [self updateNotificationMenu];
}

- (void)loadRegions {
    if (self.loadingRegions) return;
    self.loadingRegions = YES;
    [self.regionsRetryTimer invalidate];
    self.regionsRetryTimer = nil;
    __weak typeof(self) weakSelf = self;
    [self.provider loadRegions:^(NSArray<VartaRegion *> *regions, NSError *error) {
        (void)error;
        dispatch_async(dispatch_get_main_queue(), ^{
            weakSelf.loadingRegions = NO;
            weakSelf.refreshMenuItem.enabled = YES;
            weakSelf.refreshMenuItem.title = VartaString(@"refreshNow");
            if (regions.count == 0) {
                [weakSelf setStatusTitle:VartaString(@"unavailable") symbol:@"wifi.exclamationmark"];
                weakSelf.detailMenuItem.title = VartaString(@"couldNotCheck");
                weakSelf.regionsRetryTimer = [NSTimer timerWithTimeInterval:30 repeats:NO block:^(NSTimer *timer) {
                    (void)timer;
                    [weakSelf loadRegions];
                }];
                if (weakSelf.regionsRetryTimer != nil) {
                    [NSRunLoop.mainRunLoop addTimer:weakSelf.regionsRetryTimer forMode:NSRunLoopCommonModes];
                }
                return;
            }
            weakSelf.regions = regions;
            weakSelf.selectedRegion = [weakSelf regionWithID:weakSelf.store.selectedRegionID];
            if (weakSelf.selectedRegion != nil) {
                [weakSelf startMonitoringRegion:weakSelf.selectedRegion resetBaseline:NO];
            } else {
                [weakSelf setStatusTitle:VartaString(@"settingUp") symbol:@"location.circle"];
                [weakSelf showRegionPicker];
            }
        });
    }];
}

- (VartaRegion *)regionWithID:(NSString *)regionID {
    if (regionID.length == 0) return nil;
    for (VartaRegion *region in self.regions) if ([region.regionID isEqualToString:regionID]) return region;
    return nil;
}

- (void)startMonitoringRegion:(VartaRegion *)region resetBaseline:(BOOL)resetBaseline {
    self.selectedRegion = region;
    self.store.selectedRegionID = region.regionID;
    if (resetBaseline) [self.store clearMonitorState];
    self.regionMenuItem.title = [NSString stringWithFormat:@"%@ · %@", region.shortDisplayName, region.typeName];
    self.detailMenuItem.title = VartaString(@"checking");
    self.typesMenuItem.hidden = YES;
    self.checkedMenuItem.title = @"";
    [self setStatusTitle:VartaString(@"checking") symbol:@"arrow.triangle.2.circlepath"];
    [self.monitor startForRegion:region resetBaseline:resetBaseline];
}

- (void)applySnapshot:(VartaAlertSnapshot *)snapshot error:(NSError *)error {
    self.refreshMenuItem.enabled = YES;
    self.refreshMenuItem.title = VartaString(@"refreshNow");
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.timeStyle = NSDateFormatterShortStyle;
    if (snapshot == nil || error != nil) {
        [self setStatusTitle:VartaString(@"unavailable") symbol:@"wifi.exclamationmark"];
        self.detailMenuItem.title = VartaString(@"couldNotCheck");
        self.typesMenuItem.hidden = YES;
        self.checkedMenuItem.title = [NSString stringWithFormat:@"%@ %@", VartaString(@"checkFailedAt"), [formatter stringFromDate:[NSDate date]]];
        return;
    }
    switch (snapshot.state) {
        case VartaAlertStateRed:
            [self setStatusTitle:VartaString(@"redAlert") symbol:@"exclamationmark.triangle.fill"];
            self.detailMenuItem.title = VartaString(@"redDetail");
            break;
        case VartaAlertStateYellow:
            [self setStatusTitle:VartaString(@"yellowAlert") symbol:@"exclamationmark.circle.fill"];
            self.detailMenuItem.title = VartaString(@"yellowDetail");
            break;
        case VartaAlertStatePartial:
            [self setStatusTitle:VartaString(@"partialAlert") symbol:@"exclamationmark.circle"];
            self.detailMenuItem.title = VartaString(@"partialDetail");
            break;
        case VartaAlertStateClear:
            [self setStatusTitle:VartaString(@"noAlert") symbol:@"checkmark.circle.fill"];
            self.detailMenuItem.title = VartaString(@"noAirRaid");
            break;
        default:
            [self setStatusTitle:VartaString(@"unknown") symbol:@"questionmark.circle"];
            self.detailMenuItem.title = VartaString(@"couldNotCheck");
            break;
    }
    self.typesMenuItem.hidden = snapshot.alertTypes.count == 0;
    self.typesMenuItem.title = snapshot.alertTypes.count > 0 ? [NSString stringWithFormat:@"%@: %@", VartaString(@"types"), [snapshot.alertTypes componentsJoinedByString:@", "]] : @"";
    self.checkedMenuItem.title = [NSString stringWithFormat:@"%@ %@", VartaString(@"checkedAt"), [formatter stringFromDate:[NSDate date]]];
}

- (void)setStatusTitle:(NSString *)title symbol:(NSString *)symbol {
    NSButton *button = self.statusItem.button;
    button.image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:title];
    button.image.template = YES;
    button.title = [NSString stringWithFormat:@"  %@", title];
    button.imagePosition = NSImageLeft;
    button.toolTip = title;
}

- (void)menuWillOpen:(NSMenu *)menu {
    (void)menu;
    [self refreshNotificationMenu];
}

- (void)refreshNotificationMenu {
    [self updateNotificationMenu];
    __weak typeof(self) weakSelf = self;
    [self.notifications refreshPermissionWithCompletion:^{
        [weakSelf updateNotificationMenu];
    }];
}

- (void)updateNotificationMenu {
    self.notificationsMenuItem.title = self.notifications.notificationsEnabled ? VartaString(@"notificationsOn") : (self.notifications.permissionKnown ? VartaString(@"notificationSettings") : VartaString(@"enableNotifications"));
    self.soundMenuItem.title = self.notifications.soundEnabled ? VartaString(@"soundOn") : VartaString(@"soundOff");
    self.soundMenuItem.state = self.notifications.soundEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    SMAppServiceStatus autostartStatus = SMAppServiceStatusNotRegistered;
    if (@available(macOS 13.0, *)) {
        autostartStatus = [SMAppService mainAppService].status;
    }
    BOOL autostartEnabled = autostartStatus == SMAppServiceStatusEnabled;
    self.autostartMenuItem.title = autostartStatus == SMAppServiceStatusRequiresApproval
        ? VartaString(@"autostartApprovalRequired")
        : (autostartEnabled ? VartaString(@"autostartOn") : VartaString(@"enableAutostart"));
    self.autostartMenuItem.state = autostartEnabled ? NSControlStateValueOn : NSControlStateValueOff;
}

- (void)refreshNow {
    self.refreshMenuItem.enabled = NO;
    self.refreshMenuItem.title = VartaString(@"refreshing");
    if (self.selectedRegion == nil) {
        if (self.regions.count == 0) {
            [self loadRegions];
        } else {
            self.refreshMenuItem.enabled = YES;
            self.refreshMenuItem.title = VartaString(@"refreshNow");
            [self showRegionPicker];
        }
        return;
    }
    [self.monitor refresh];
}

- (void)showRegionPicker {
    if (self.regions.count == 0) {
        [self loadRegions];
        return;
    }
    if (self.pickerController != nil && self.pickerController.window.isVisible) {
        [NSApp activateIgnoringOtherApps:YES];
        [self.pickerController.window makeKeyAndOrderFront:self];
        return;
    }
    __weak typeof(self) weakSelf = self;
    self.pickerController = [[VartaRegionPickerController alloc] initWithRegions:self.regions selection:^(VartaRegion *region) {
        [weakSelf startMonitoringRegion:region resetBaseline:YES];
        if (!weakSelf.notifications.permissionKnown) [weakSelf offerNotifications];
    }];
    [NSApp activateIgnoringOtherApps:YES];
    [self.pickerController.window center];
    [self.pickerController showWindow:self];
    [self.pickerController.window makeKeyAndOrderFront:self];
}

- (void)offerNotifications {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = VartaString(@"enableNotifications");
    alert.informativeText = VartaString(@"notificationPrompt");
    [alert addButtonWithTitle:VartaString(@"enableNotifications")];
    [alert addButtonWithTitle:VartaString(@"notNow")];
    [NSApp activateIgnoringOtherApps:YES];
    if ([alert runModal] == NSAlertFirstButtonReturn) [self.notifications requestPermission];
}

- (void)notificationAction {
    __weak typeof(self) weakSelf = self;
    [self.notifications refreshPermissionWithCompletion:^{
        [weakSelf performNotificationAction];
    }];
}

- (void)performNotificationAction {
    if (!self.notifications.permissionKnown) {
        [self.notifications requestPermission];
    } else if (!self.notifications.notificationsEnabled) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = VartaString(@"notificationsOff");
        alert.informativeText = VartaString(@"notificationsDenied");
        [alert addButtonWithTitle:VartaString(@"openSettings")];
        [alert addButtonWithTitle:VartaString(@"cancel")];
        [NSApp activateIgnoringOtherApps:YES];
        if ([alert runModal] == NSAlertFirstButtonReturn) [self.notifications openNotificationSettings];
    } else {
        [self.notifications openNotificationSettings];
    }
}

- (void)toggleSound {
    self.notifications.soundEnabled = !self.notifications.soundEnabled;
    [NSUserDefaults.standardUserDefaults setBool:self.notifications.soundEnabled forKey:@"notificationSoundEnabled"];
    [self updateNotificationMenu];
}

- (void)toggleAutostart {
    if (@available(macOS 13.0, *)) {
        SMAppService *service = [SMAppService mainAppService];
        NSError *error = nil;
        if (service.status == SMAppServiceStatusEnabled) {
            [service unregisterAndReturnError:&error];
        } else if (service.status == SMAppServiceStatusRequiresApproval) {
            [SMAppService openSystemSettingsLoginItems];
        } else {
            [service registerAndReturnError:&error];
            if (error == nil && service.status == SMAppServiceStatusRequiresApproval) {
                [SMAppService openSystemSettingsLoginItems];
            }
        }
        if (error != nil) {
            NSLog(@"VartaMenuBar: autostart toggle failed: %@", error.localizedDescription);
            NSAlert *alert = [[NSAlert alloc] init];
            alert.messageText = VartaString(@"autostartFailed");
            alert.informativeText = error.localizedDescription;
            [alert addButtonWithTitle:@"OK"];
            [NSApp activateIgnoringOtherApps:YES];
            [alert runModal];
        }
    }
    [self updateNotificationMenu];
}

- (void)openSource { [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"https://siren.pp.ua/"]]; }

- (void)showAbout {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = VartaString(@"appTitle");
    alert.informativeText = VartaString(@"aboutMessage");
    [alert addButtonWithTitle:@"OK"];
    [NSApp activateIgnoringOtherApps:YES];
    [alert runModal];
}

- (void)quit { [NSApp terminate:nil]; }

@end
