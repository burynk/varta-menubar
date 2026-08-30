#import "VartaStateStore.h"

@interface VartaStateStore ()
@property(nonatomic, strong) NSURL *stateURL;
@end

@implementation VartaStateStore

- (instancetype)init {
    self = [super init];
    if (self) {
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        _selectedRegionID = [defaults stringForKey:@"selectedRegionID"];
        NSURL *applicationSupport = [[[NSFileManager defaultManager] URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask] firstObject];
        NSURL *directory = [applicationSupport URLByAppendingPathComponent:@"Varta Menu Bar" isDirectory:YES];
        [[NSFileManager defaultManager] createDirectoryAtURL:directory withIntermediateDirectories:YES attributes:nil error:nil];
        _stateURL = [directory URLByAppendingPathComponent:@"monitor-state.json"];
    }
    return self;
}

- (void)setSelectedRegionID:(NSString *)selectedRegionID {
    _selectedRegionID = [selectedRegionID copy];
    if (selectedRegionID.length > 0) {
        [NSUserDefaults.standardUserDefaults setObject:selectedRegionID forKey:@"selectedRegionID"];
    } else {
        [NSUserDefaults.standardUserDefaults removeObjectForKey:@"selectedRegionID"];
    }
}

- (NSDictionary *)storedMonitorState {
    NSData *data = [NSData dataWithContentsOfURL:self.stateURL];
    if (data == nil) return nil;
    id object = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [object isKindOfClass:NSDictionary.class] ? object : nil;
}

- (void)saveMonitorState:(NSDictionary *)state {
    if (![state isKindOfClass:NSDictionary.class]) return;
    NSError *error = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:state options:NSJSONWritingPrettyPrinted error:&error];
    if (error != nil) return;
    NSURL *temporaryURL = [self.stateURL URLByAppendingPathExtension:@"tmp"];
    if ([data writeToURL:temporaryURL options:NSDataWritingAtomic error:nil]) {
        if ([[NSFileManager defaultManager] fileExistsAtPath:self.stateURL.path]) {
            [[NSFileManager defaultManager] replaceItemAtURL:self.stateURL withItemAtURL:temporaryURL backupItemName:nil options:0 resultingItemURL:nil error:nil];
        } else {
            [[NSFileManager defaultManager] moveItemAtURL:temporaryURL toURL:self.stateURL error:nil];
        }
    }
}

- (void)clearMonitorState {
    [[NSFileManager defaultManager] removeItemAtURL:self.stateURL error:nil];
}

@end
