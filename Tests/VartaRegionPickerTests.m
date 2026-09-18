#import <AppKit/AppKit.h>
#import "../Sources/VartaMenuBar/VartaRegionPickerController.h"
#import "../Sources/VartaMenuBar/VartaLocalization.h"

// Exercise the controller without opening a window or synthesizing user input.
@interface VartaRegionPickerController (TestAccess)
@property(nonatomic, readonly) NSOutlineView *outlineView;
@property(nonatomic, readonly) NSButton *expandAllButton;
@property(nonatomic, readonly) NSButton *collapseAllButton;
@property(nonatomic, readonly) NSButton *chooseButton;
@property(nonatomic, readonly) NSArray *searchResults;
@property(nonatomic, readonly) NSUInteger searchRequestToken;
- (void)enterSearchMode;
- (void)exitSearchMode;
- (void)performSearchWithQuery:(NSString *)query;
- (NSInteger)rankForNode:(id)node query:(NSString *)query;
- (void)expandAll:(id)sender;
- (void)collapseAll:(id)sender;
@end

@interface DelayedSearchPicker : VartaRegionPickerController {
    dispatch_once_t _delayOnce;
}
@property(nonatomic, strong) dispatch_semaphore_t searchStarted;
@property(nonatomic, strong) dispatch_semaphore_t releaseSearch;
@property(atomic) BOOL searchTimedOut;
@property(nonatomic) BOOL observeTokenReads;
@property(nonatomic) NSUInteger tokenReadCount;
@end

@implementation DelayedSearchPicker
- (NSInteger)rankForNode:(id)node query:(NSString *)query {
    if ([query isEqualToString:@"Alpha"]) {
        dispatch_once(&_delayOnce, ^{
            dispatch_semaphore_signal(self.searchStarted);
            self.searchTimedOut = dispatch_semaphore_wait(self.releaseSearch,
                dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) != 0;
        });
    }
    return [super rankForNode:node query:query];
}

- (NSUInteger)searchRequestToken {
    // The completion reads this token before deciding whether to apply results.
    if (self.observeTokenReads) self.tokenReadCount += 1;
    return [super searchRequestToken];
}
@end

static NSUInteger checks = 0;

static void Check(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"FAIL: %@", message);
        exit(1);
    }
    checks += 1;
}

static BOOL WaitUntil(BOOL (^condition)(void)) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:5];
    while (!condition() && deadline.timeIntervalSinceNow > 0) {
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }
    return condition();
}

static VartaRegion *Region(NSString *regionID, NSString *name, NSString *path,
                           NSString *parentID, VartaRegionType type, NSInteger depth) {
    return [[VartaRegion alloc] initWithID:regionID ukrainianName:name englishName:name
        ukrainianPath:path englishPath:path parentID:parentID type:type depth:depth];
}

static NSString *RegionID(id node) {
    VartaRegion *region = [node valueForKey:@"region"];
    return region.regionID;
}

static void CheckButtonLayout(VartaRegionPickerController *picker, NSString *sizeName) {
    [picker.window.contentView layoutSubtreeIfNeeded];
    NSButton *expand = picker.expandAllButton;
    NSButton *collapse = picker.collapseAllButton;
    NSRect expandRect = [expand alignmentRectForFrame:expand.frame];
    NSRect collapseRect = [collapse alignmentRectForFrame:collapse.frame];
    NSRect chooseRect = [picker.chooseButton alignmentRectForFrame:picker.chooseButton.frame];

    Check(expandRect.size.width >= expand.intrinsicContentSize.width - 0.5,
          [sizeName stringByAppendingString:@": Expand All keeps its intrinsic width"]);
    Check(collapseRect.size.width >= collapse.intrinsicContentSize.width - 0.5,
          [sizeName stringByAppendingString:@": Collapse All keeps its intrinsic width"]);
    Check(NSMinX(collapseRect) - NSMaxX(expandRect) >= 7.5,
          [sizeName stringByAppendingString:@": expansion buttons have an 8-point gap"]);
    Check(NSMinX(chooseRect) - NSMaxX(collapseRect) >= 15.5,
          [sizeName stringByAppendingString:@": bulk actions do not overlap Choose"]);
    Check(!expand.hasAmbiguousLayout && !collapse.hasAmbiguousLayout,
          [sizeName stringByAppendingString:@": expansion button layout is determined"]);
}

static void CheckExpansion(VartaRegionPickerController *picker) {
    NSOutlineView *outline = picker.outlineView;
    [outline reloadData];
    Check(outline.numberOfRows == 2, @"tree initially shows its two roots");
    id alpha = [outline itemAtRow:0];
    Check([RegionID(alpha) isEqualToString:@"A"], @"fixture roots are sorted");
    [outline expandItem:alpha];
    Check(outline.numberOfRows == 3, @"individual disclosure reveals a child");
    id beta = [outline itemAtRow:1];
    [outline expandItem:beta];
    Check(outline.numberOfRows == 4, @"nested disclosure reveals a grandchild");

    [outline collapseItem:beta];
    [picker enterSearchMode];
    Check(outline.numberOfRows == 0, @"search begins with an empty flat list");
    Check(!picker.expandAllButton.enabled && !picker.collapseAllButton.enabled,
          @"bulk expansion is disabled during search");
    [picker expandAll:nil];
    Check(outline.numberOfRows == 0, @"bulk actions cannot expand search results");
    [picker exitSearchMode];
    Check(outline.numberOfRows == 3 && [outline isItemExpanded:alpha] && ![outline isItemExpanded:beta],
          @"clearing search restores partial expansion");
    Check(picker.expandAllButton.enabled && picker.collapseAllButton.enabled,
          @"clearing search enables bulk actions");

    [picker expandAll:nil];
    Check(outline.numberOfRows == 4, @"Expand All reveals every level");
    [picker enterSearchMode];
    [picker exitSearchMode];
    Check(outline.numberOfRows == 4, @"clearing search restores full expansion");
    [picker collapseAll:nil];
    Check(outline.numberOfRows == 2, @"Collapse All hides every descendant");
    [picker enterSearchMode];
    [picker exitSearchMode];
    Check(outline.numberOfRows == 2, @"clearing search preserves collapsed roots");
}

static void CheckStaleSearch(DelayedSearchPicker *picker) {
    picker.searchStarted = dispatch_semaphore_create(0);
    picker.releaseSearch = dispatch_semaphore_create(0);
    [picker enterSearchMode];
    [picker performSearchWithQuery:@"Alpha"];
    Check(dispatch_semaphore_wait(picker.searchStarted,
          dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0,
          @"older search reaches its controlled pause");

    [picker performSearchWithQuery:@"Delta"];
    Check(WaitUntil(^BOOL { return picker.searchResults.count == 1; }),
          @"newer search completes while the older search is paused");
    Check([RegionID(picker.searchResults.firstObject) isEqualToString:@"D"],
          @"newer search displays its matching region");
    picker.observeTokenReads = YES;
    dispatch_semaphore_signal(picker.releaseSearch);
    Check(WaitUntil(^BOOL { return picker.tokenReadCount > 0; }),
          @"older search completion actually checks its obsolete token");
    picker.observeTokenReads = NO;
    Check(!picker.searchTimedOut, @"delayed search was explicitly released");
    Check(picker.searchResults.count == 1 && [RegionID(picker.searchResults.firstObject) isEqualToString:@"D"],
          @"older completion cannot replace the newer results");
    [picker exitSearchMode];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSArray *regions = @[
            Region(@"A", @"Alpha", @"Alpha", nil, VartaRegionTypeState, 0),
            Region(@"B", @"Beta", @"Alpha / Beta", @"A", VartaRegionTypeDistrict, 1),
            Region(@"C", @"Gamma", @"Alpha / Beta / Gamma", @"B", VartaRegionTypeCommunity, 2),
            Region(@"D", @"Delta", @"Delta", nil, VartaRegionTypeState, 0)
        ];
        DelayedSearchPicker *picker = [[DelayedSearchPicker alloc] initWithRegions:regions selection:nil];
        CheckButtonLayout(picker, @"default size");
        NSRect minimumFrame = picker.window.frame;
        minimumFrame.size = picker.window.minSize;
        [picker.window setFrame:minimumFrame display:NO];
        CheckButtonLayout(picker, @"minimum size");
        CheckExpansion(picker);
        CheckStaleSearch(picker);
        NSArray *kyivRegions = @[
            Region(@"city", @"m. Kyiv", @"m. Kyiv", nil, VartaRegionTypeState, 0),
            Region(@"oblast", @"Kyivska oblast", @"Kyivska oblast", nil, VartaRegionTypeState, 0),
            Region(@"district", @"Buchanskyi raion", @"Kyivska oblast / Buchanskyi raion", @"oblast", VartaRegionTypeDistrict, 1)
        ];
        VartaRegionPickerController *searchPicker = [[VartaRegionPickerController alloc] initWithRegions:kyivRegions selection:nil];
        [searchPicker enterSearchMode];
        [searchPicker performSearchWithQuery:@"kyiv"];
        Check(WaitUntil(^BOOL { return searchPicker.searchResults.count == 3; }), @"Kyiv search completes");
        Check([RegionID(searchPicker.searchResults.firstObject) isEqualToString:@"city"], @"exact city match precedes oblast and ancestry matches");
        Check(searchPicker.expandAllButton.hidden && searchPicker.collapseAllButton.hidden, @"irrelevant tree controls are hidden during search");
        NSTableCellView *row = (id)[searchPicker.outlineView.delegate outlineView:searchPicker.outlineView viewForTableColumn:searchPicker.outlineView.tableColumns.firstObject item:searchPicker.searchResults.lastObject];
        Check([row.textField.stringValue isEqualToString:@"Buchanskyi raion"], @"search row shows only the place name");
        Check([[(NSTextField *)[row viewWithTag:102] stringValue] isEqualToString:@"Kyivska oblast"], @"search row places ancestry on a separate line");
        NSLog(@"%lu picker checks passed (%@)", (unsigned long)checks, VartaUseEnglish() ? @"en" : @"uk");
        return 0;
    }
}
