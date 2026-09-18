#import "VartaAPIProvider.h"
#import "VartaTransliteration.h"

static NSString * const VartaAPIBaseURL = @"https://siren.pp.ua/api/v3";
static NSTimeInterval const VartaRequestTimeout = 15;

@interface VartaAPIProvider ()
@property(nonatomic, strong) NSURLSession *session;
@property(nonatomic, strong) NSMutableDictionary<NSString *, VartaRegion *> *regionsByID;
@property(nonatomic, strong) NSURL *regionsCacheURL;
@end

@implementation VartaAPIProvider

- (instancetype)init {
    self = [super init];
    if (self) {
        NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        configuration.timeoutIntervalForRequest = VartaRequestTimeout;
        configuration.timeoutIntervalForResource = VartaRequestTimeout + 5;
        configuration.HTTPAdditionalHeaders = @{
            @"Accept": @"application/json",
            @"Accept-Encoding": @"gzip, deflate",
            @"User-Agent": @"VartaMenuBar/1.0 (macOS)"
        };
        _session = [NSURLSession sessionWithConfiguration:configuration];

        _regionsByID = [NSMutableDictionary dictionary];
        NSURL *cacheDirectory = [[[NSFileManager defaultManager] URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:@"Varta Menu Bar" isDirectory:YES];
        _regionsCacheURL = [cacheDirectory URLByAppendingPathComponent:@"regions.json"];
    }
    return self;
}

- (void)loadRegions:(VartaRegionsCompletion)completion {
    [self requestPath:@"regions" completion:^(id json, NSError *error) {
        if (error != nil) {
            NSData *cachedData = [NSData dataWithContentsOfURL:self.regionsCacheURL];
            id cachedJSON = cachedData != nil ? [NSJSONSerialization JSONObjectWithData:cachedData options:0 error:nil] : nil;
            if (cachedJSON != nil) {
                [self parseRegionsJSON:cachedJSON completion:completion];
            } else {
                completion(nil, error);
            }
            return;
        }
        [[NSFileManager defaultManager] createDirectoryAtURL:[self.regionsCacheURL URLByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:nil];
        NSData *cacheData = [NSJSONSerialization dataWithJSONObject:json options:0 error:nil];
        [cacheData writeToURL:self.regionsCacheURL options:NSDataWritingAtomic error:nil];
        [self parseRegionsJSON:json completion:completion];
    }];
}

- (void)parseRegionsJSON:(id)json completion:(VartaRegionsCompletion)completion {
        NSDictionary *container = [json isKindOfClass:NSDictionary.class] ? json : nil;
        NSArray *states = [container[@"states"] isKindOfClass:NSArray.class] ? container[@"states"] : nil;
        if (states == nil) {
            completion(nil, [self errorWithDescription:@"The regions response had an unexpected format."]);
            return;
        }

        NSMutableArray<VartaRegion *> *regions = [NSMutableArray array];
        [self.regionsByID removeAllObjects];
        for (NSDictionary *state in states) {
            [self appendRegionDictionary:state parent:nil parentUkrainianPath:@"" parentEnglishPath:@"" depth:0 toArray:regions];
        }
        if (regions.count == 0) {
            completion(nil, [self errorWithDescription:@"The regions response was empty."]);
        } else {
            completion(regions, nil);
        }
}

- (void)loadSnapshotForRegion:(VartaRegion *)region completion:(VartaSnapshotCompletion)completion {
    if (self.regionsByID[region.regionID] == nil) {
        completion(nil, [self errorWithDescription:@"The selected region is missing from the region list."]);
        return;
    }

    // The selected endpoint includes ancestors, but omits alerts confined to children.
    // Require both responses before declaring clear; an active alert in either wins.
    dispatch_group_t requests = dispatch_group_create();
    __block id selectedJSON = nil;
    __block id globalJSON = nil;
    __block NSError *selectedError = nil;
    __block NSError *globalError = nil;
    dispatch_group_enter(requests);
    [self requestPath:[NSString stringWithFormat:@"alerts/%@", region.regionID] completion:^(id json, NSError *error) {
        selectedJSON = json;
        selectedError = error;
        dispatch_group_leave(requests);
    }];
    dispatch_group_enter(requests);
    [self requestPath:@"alerts" completion:^(id json, NSError *error) {
        globalJSON = json;
        globalError = error;
        dispatch_group_leave(requests);
    }];
    dispatch_group_notify(requests, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *error = selectedError ?: globalError;
        if (error == nil) error = [self validateAlertResponses:selectedJSON expectedRegionID:region.regionID];
        if (error == nil) error = [self validateAlertResponses:globalJSON expectedRegionID:nil];
        if (error != nil) {
            completion(nil, error);
            return;
        }
        NSDictionary *selectedResponse = [(NSArray *)selectedJSON firstObject];
        completion([self snapshotForRegion:region selectedResponse:selectedResponse globalResponses:globalJSON], nil);
    });
}

- (NSError *)validateAlertResponses:(id)json expectedRegionID:(NSString *)expectedRegionID {
    if (![json isKindOfClass:NSArray.class] || (expectedRegionID != nil && [(NSArray *)json count] != 1)) {
        return [self errorWithDescription:@"The alert response had an unexpected format."];
    }
    // An empty global feed is valid; a missing or malformed activeAlerts field is not.
    for (id item in (NSArray *)json) {
        if (![item isKindOfClass:NSDictionary.class]) {
            return [self errorWithDescription:@"The alert response had an unexpected region."];
        }
        NSDictionary *response = item;
        NSString *responseID = [self stringValue:response[@"regionId"]];
        if (responseID.length == 0 || (expectedRegionID != nil && ![responseID isEqualToString:expectedRegionID])) {
            return [self errorWithDescription:@"The alert response did not identify the requested region."];
        }
        if (![response[@"activeAlerts"] isKindOfClass:NSArray.class] ||
            [self dateFromISO8601:[self stringValue:response[@"lastUpdate"]]] == nil) {
            return [self errorWithDescription:@"The alert response had invalid alerts or an invalid timestamp."];
        }
        for (id alertItem in response[@"activeAlerts"]) {
            if (![alertItem isKindOfClass:NSDictionary.class]) {
                return [self errorWithDescription:@"The alert response contained an invalid alert."];
            }
            NSDictionary *alert = alertItem;
            NSString *sourceID = [self stringValue:alert[@"regionId"]];
            NSString *type = [alert[@"type"] isKindOfClass:NSString.class] ? alert[@"type"] : @"";
            if (sourceID.length == 0 || type.length == 0 ||
                [self dateFromISO8601:[self stringValue:alert[@"lastUpdate"]]] == nil ||
                ![alert[@"activeAlertLevels"] isKindOfClass:NSArray.class]) {
                return [self errorWithDescription:@"The alert response contained an invalid alert."];
            }
            if (self.regionsByID[sourceID] == nil) {
                return [self errorWithDescription:@"An alert region is missing from the region list. Restart the app to reload regions."];
            }
            if (expectedRegionID != nil && ![sourceID isEqualToString:expectedRegionID] &&
                ![self regionID:sourceID isAncestorOf:expectedRegionID] &&
                ![self regionID:sourceID isDescendantOf:expectedRegionID]) {
                return [self errorWithDescription:@"The selected region response contained an unrelated alert."];
            }
            for (id levelItem in alert[@"activeAlertLevels"]) {
                if (![levelItem isKindOfClass:NSDictionary.class]) {
                    return [self errorWithDescription:@"The alert response contained an invalid alert level."];
                }
                NSDictionary *level = levelItem;
                NSString *name = [self stringValue:level[@"alertLevel"]];
                if (([name caseInsensitiveCompare:@"Red"] != NSOrderedSame &&
                     [name caseInsensitiveCompare:@"Yellow"] != NSOrderedSame) ||
                    (level[@"createdAt"] != nil && [self dateFromISO8601:[self stringValue:level[@"createdAt"]]] == nil)) {
                    return [self errorWithDescription:@"The alert response contained an invalid alert level."];
                }
            }
        }
    }
    return nil;
}

- (VartaAlertState)levelForAlert:(NSDictionary *)alert {
    for (NSDictionary *level in alert[@"activeAlertLevels"]) {
        if ([[self stringValue:level[@"alertLevel"]] caseInsensitiveCompare:@"Red"] == NSOrderedSame) {
            return VartaAlertStateRed;
        }
    }
    return VartaAlertStateYellow;
}

- (VartaAlertSnapshot *)snapshotForRegion:(VartaRegion *)region
                        selectedResponse:(NSDictionary *)selectedResponse
                         globalResponses:(NSArray *)globalResponses {
    NSMutableDictionary<NSString *, NSDictionary *> *alertsBySourceAndType = [NSMutableDictionary dictionary];
    NSArray *responses = [globalResponses arrayByAddingObject:selectedResponse];
    for (NSDictionary *response in responses) {
        for (NSDictionary *alert in response[@"activeAlerts"]) {
            NSString *sourceID = [self stringValue:alert[@"regionId"]];
            if (![sourceID isEqualToString:region.regionID] &&
                ![self regionID:sourceID isAncestorOf:region.regionID] &&
                ![self regionID:sourceID isDescendantOf:region.regionID]) continue;
            NSString *key = [NSString stringWithFormat:@"%@/%@", sourceID, [self stringValue:alert[@"type"]].uppercaseString];
            NSDictionary *previous = alertsBySourceAndType[key];
            NSDate *updatedAt = [self dateFromISO8601:[self stringValue:alert[@"lastUpdate"]]];
            NSDate *previousUpdate = [self dateFromISO8601:[self stringValue:previous[@"lastUpdate"]]];
            NSComparisonResult order = previousUpdate != nil ? [updatedAt compare:previousUpdate] : NSOrderedDescending;
            // Inherited copies can repeat a source. Prefer the newest version, and
            // conservatively retain red if equally recent copies disagree on level.
            if (previous == nil || order == NSOrderedDescending ||
                (order == NSOrderedSame && [self levelForAlert:alert] == VartaAlertStateRed)) {
                alertsBySourceAndType[key] = alert;
            }
        }
    }

    NSMutableSet<NSString *> *types = [NSMutableSet set];
    NSMutableSet<NSString *> *sourceIDs = [NSMutableSet set];
    NSMutableArray<NSString *> *eventParts = [NSMutableArray array];
    NSDate *eventDate = nil;
    BOOL coversSelectedRegion = NO;
    VartaAlertState coveringLevel = VartaAlertStateYellow;
    for (NSDictionary *alert in alertsBySourceAndType.allValues) {
        NSString *sourceID = [self stringValue:alert[@"regionId"]];
        NSString *type = [self stringValue:alert[@"type"]].uppercaseString;
        NSString *lastUpdate = [self stringValue:alert[@"lastUpdate"]];
        [sourceIDs addObject:sourceID];
        [types addObject:type];
        [eventParts addObject:[NSString stringWithFormat:@"%@/%@/%@", sourceID, type, lastUpdate]];
        NSDate *startedAt = nil;
        for (NSDictionary *level in alert[@"activeAlertLevels"]) {
            NSDate *createdAt = [self dateFromISO8601:[self stringValue:level[@"createdAt"]]];
            if (createdAt != nil && (startedAt == nil || [createdAt compare:startedAt] == NSOrderedAscending)) startedAt = createdAt;
        }
        if (startedAt == nil) startedAt = [self dateFromISO8601:lastUpdate];
        if (eventDate == nil || [startedAt compare:eventDate] == NSOrderedAscending) eventDate = startedAt;
        if ([sourceID isEqualToString:region.regionID] || [self regionID:sourceID isAncestorOf:region.regionID]) {
            coversSelectedRegion = YES;
            if ([self levelForAlert:alert] == VartaAlertStateRed) coveringLevel = VartaAlertStateRed;
        }
    }

    VartaAlertState state = VartaAlertStateClear;
    if (alertsBySourceAndType.count > 0) state = coversSelectedRegion ? coveringLevel : VartaAlertStatePartial;
    NSString *responseLastUpdate = [self stringValue:selectedResponse[@"lastUpdate"]];
    if (eventDate == nil) {
        // Ended child/ancestor alerts disappear from the active feed. The selected
        // region's own update can be stale, so all-clear uses the observation time.
        eventDate = [NSDate date];
    }
    NSArray *sortedParts = [eventParts sortedArrayUsingSelector:@selector(compare:)];
    NSString *eventKey = [NSString stringWithFormat:@"%@|%ld|%@", region.regionID, (long)state, [sortedParts componentsJoinedByString:@";"]];
    return [[VartaAlertSnapshot alloc] initWithState:state
                                         eventDate:eventDate
                                          eventKey:eventKey
                                        alertTypes:[types.allObjects sortedArrayUsingSelector:@selector(compare:)]
                                   sourceRegionIDs:[sourceIDs.allObjects sortedArrayUsingSelector:@selector(compare:)]
                                  sourceLastUpdate:responseLastUpdate];
}

- (void)requestPath:(NSString *)path completion:(void (^)(id json, NSError *error))completion {
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"%@/%@", VartaAPIBaseURL, path]];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"GET";
    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSHTTPURLResponse *httpResponse = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;
        if (error != nil) {
            completion(nil, error);
            return;
        }
        if (httpResponse == nil || httpResponse.statusCode < 200 || httpResponse.statusCode >= 300) {
            NSString *description = httpResponse != nil
                ? [NSString stringWithFormat:@"The alert service returned HTTP %ld.", (long)httpResponse.statusCode]
                : @"The alert service returned an invalid response.";
            completion(nil, [self errorWithDescription:description]);
            return;
        }
        NSError *jsonError = nil;
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonError];
        completion(json, jsonError);
    }];
    [task resume];
}

- (void)appendRegionDictionary:(NSDictionary *)dictionary
                         parent:(NSString *)parentID
           parentUkrainianPath:(NSString *)parentUkrainianPath
              parentEnglishPath:(NSString *)parentEnglishPath
                          depth:(NSInteger)depth
                         toArray:(NSMutableArray<VartaRegion *> *)regions {
    if (![dictionary isKindOfClass:NSDictionary.class]) return;
    NSString *regionID = [self stringValue:dictionary[@"regionId"]];
    NSString *ukrainianName = [self stringValue:dictionary[@"regionName"]];
    NSString *englishName = [self stringValue:dictionary[@"regionEngName"]];
    if (englishName.length == 0) {
        englishName = VartaLatinized(ukrainianName);
    }
    NSString *ukrainianPath = parentUkrainianPath.length > 0 ? [NSString stringWithFormat:@"%@ / %@", parentUkrainianPath, ukrainianName] : ukrainianName;
    NSString *englishPath = parentEnglishPath.length > 0 ? [NSString stringWithFormat:@"%@ / %@", parentEnglishPath, englishName] : englishName;
    VartaRegionType type = [self regionTypeFromString:[self stringValue:dictionary[@"regionType"]]];
    if (regionID.length > 0 && ukrainianName.length > 0) {
        VartaRegion *region = [[VartaRegion alloc] initWithID:regionID ukrainianName:ukrainianName englishName:englishName ukrainianPath:ukrainianPath englishPath:englishPath parentID:parentID type:type depth:depth];
        [regions addObject:region];
        self.regionsByID[regionID] = region;
    }
    NSArray *children = [dictionary[@"regionChildIds"] isKindOfClass:NSArray.class] ? dictionary[@"regionChildIds"] : @[];
    for (NSDictionary *child in children) {
        [self appendRegionDictionary:child parent:regionID parentUkrainianPath:ukrainianPath parentEnglishPath:englishPath depth:depth + 1 toArray:regions];
    }
}

- (BOOL)regionID:(NSString *)candidateID isDescendantOf:(NSString *)ancestorID {
    if (candidateID.length == 0 || ancestorID.length == 0) return NO;
    VartaRegion *candidate = self.regionsByID[candidateID];
    NSMutableSet<NSString *> *visited = [NSMutableSet set];
    while (candidate.parentID.length > 0 && ![visited containsObject:candidate.regionID]) {
        if ([candidate.parentID isEqualToString:ancestorID]) return YES;
        [visited addObject:candidate.regionID];
        candidate = self.regionsByID[candidate.parentID];
        if (candidate == nil) break;
    }
    return NO;
}

- (BOOL)regionID:(NSString *)candidateID isAncestorOf:(NSString *)descendantID {
    return [self regionID:descendantID isDescendantOf:candidateID];
}

- (VartaRegionType)regionTypeFromString:(NSString *)value {
    if ([value caseInsensitiveCompare:@"State"] == NSOrderedSame) return VartaRegionTypeState;
    if ([value caseInsensitiveCompare:@"District"] == NSOrderedSame) return VartaRegionTypeDistrict;
    if ([value caseInsensitiveCompare:@"Community"] == NSOrderedSame) return VartaRegionTypeCommunity;
    return VartaRegionTypeUnknown;
}

- (NSString *)stringValue:(id)value {
    if ([value isKindOfClass:NSString.class]) return value;
    if ([value respondsToSelector:@selector(stringValue)]) return [value stringValue];
    return @"";
}

- (NSDate *)dateFromISO8601:(NSString *)value {
    if (value.length == 0) return nil;
    NSISO8601DateFormatter *formatter = [[NSISO8601DateFormatter alloc] init];
    formatter.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
    NSDate *date = [formatter dateFromString:value];
    if (date != nil) return date;
    formatter.formatOptions = NSISO8601DateFormatWithInternetDateTime;
    return [formatter dateFromString:value];
}

- (NSError *)errorWithDescription:(NSString *)description {
    return [NSError errorWithDomain:@"VartaAPIError" code:1 userInfo:@{NSLocalizedDescriptionKey: description}];
}

@end
