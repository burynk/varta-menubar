#import <AppKit/AppKit.h>
#import "VartaAppDelegate.h"

int main(void) {
    @autoreleasepool {
        NSApplication *application = NSApplication.sharedApplication;
        application.activationPolicy = NSApplicationActivationPolicyAccessory;
        VartaAppDelegate *delegate = [[VartaAppDelegate alloc] init];
        application.delegate = delegate;
        [application run];
    }
    return 0;
}
