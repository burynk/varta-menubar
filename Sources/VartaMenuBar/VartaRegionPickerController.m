#import "VartaRegionPickerController.h"
#import "VartaLocalization.h"

@interface VartaRegionPickerController () <NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate>
@property(nonatomic, copy) NSArray<VartaRegion *> *regions;
@property(nonatomic, copy) NSArray<VartaRegion *> *filteredRegions;
@property(nonatomic, copy) VartaRegionSelection selection;
@property(nonatomic, strong) NSSearchField *searchField;
@property(nonatomic, strong) NSTableView *tableView;
@property(nonatomic, strong) NSButton *chooseButton;
@end

@implementation VartaRegionPickerController

- (instancetype)initWithRegions:(NSArray<VartaRegion *> *)regions selection:(VartaRegionSelection)selection {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 620, 500)
                                                    styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
                                                      backing:NSBackingStoreBuffered
                                                        defer:NO];
    self = [super initWithWindow:window];
    if (self) {
        _regions = [regions copy];
        _filteredRegions = [self sortedRegions:_regions];
        _selection = [selection copy];
        window.title = VartaString(@"selectRegion");
        [self buildView];
    }
    return self;
}

- (BOOL)regionIsTown:(VartaRegion *)region {
    NSString *name = region.ukrainianName;
    return [name hasPrefix:@"м. "] || [name hasPrefix:@"м."] || [name containsString:@"місто"];
}

- (NSArray<VartaRegion *> *)sortedRegions:(NSArray<VartaRegion *> *)regions {
    return [regions sortedArrayUsingComparator:^NSComparisonResult(VartaRegion *a, VartaRegion *b) {
        BOOL aTown = [self regionIsTown:a];
        BOOL bTown = [self regionIsTown:b];
        if (aTown != bTown) return aTown ? NSOrderedAscending : NSOrderedDescending;
        return [a.displayName compare:b.displayName options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch];
    }];
}

- (void)buildView {
    NSView *content = self.window.contentView;
    NSTextField *title = [NSTextField labelWithString:VartaString(@"selectRegion")];
    title.font = [NSFont systemFontOfSize:22 weight:NSFontWeightSemibold];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:title];

    NSTextField *help = [NSTextField wrappingLabelWithString:VartaString(@"regionHelp")];
    help.textColor = NSColor.secondaryLabelColor;
    help.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:help];

    self.searchField = [[NSSearchField alloc] init];
    self.searchField.placeholderString = VartaString(@"searchRegions");
    self.searchField.delegate = self;
    self.searchField.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:self.searchField];

    NSScrollView *scrollView = [[NSScrollView alloc] init];
    scrollView.hasVerticalScroller = YES;
    scrollView.borderType = NSBezelBorder;
    scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:scrollView];

    self.tableView = [[NSTableView alloc] init];
    NSTableColumn *regionColumn = [[NSTableColumn alloc] initWithIdentifier:@"region"];
    regionColumn.title = VartaString(@"selectRegion");
    regionColumn.width = 480;
    [self.tableView addTableColumn:regionColumn];
    self.tableView.headerView = nil;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.rowHeight = 30;
    scrollView.documentView = self.tableView;

    self.chooseButton = [NSButton buttonWithTitle:VartaString(@"choose") target:self action:@selector(choose)];
    self.chooseButton.bezelStyle = NSBezelStyleRounded;
    self.chooseButton.keyEquivalent = @"\r";
    self.chooseButton.enabled = NO;
    self.chooseButton.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:self.chooseButton];

    NSButton *cancelButton = [NSButton buttonWithTitle:VartaString(@"cancel") target:self action:@selector(cancel)];
    cancelButton.bezelStyle = NSBezelStyleRounded;
    cancelButton.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:cancelButton];

    [NSLayoutConstraint activateConstraints:@[
        [title.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:24],
        [title.topAnchor constraintEqualToAnchor:content.topAnchor constant:22],
        [help.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [help.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-24],
        [help.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:8],
        [self.searchField.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [self.searchField.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-24],
        [self.searchField.topAnchor constraintEqualToAnchor:help.bottomAnchor constant:18],
        [scrollView.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [scrollView.trailingAnchor constraintEqualToAnchor:self.searchField.trailingAnchor],
        [scrollView.topAnchor constraintEqualToAnchor:self.searchField.bottomAnchor constant:10],
        [scrollView.bottomAnchor constraintEqualToAnchor:self.chooseButton.topAnchor constant:-16],
        [cancelButton.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-24],
        [cancelButton.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-20],
        [self.chooseButton.trailingAnchor constraintEqualToAnchor:cancelButton.leadingAnchor constant:-10],
        [self.chooseButton.bottomAnchor constraintEqualToAnchor:cancelButton.bottomAnchor],
        [self.chooseButton.widthAnchor constraintGreaterThanOrEqualToConstant:90]
    ]];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView { return self.filteredRegions.count; }

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
    NSTableCellView *cell = [tableView makeViewWithIdentifier:@"RegionCell" owner:self];
    if (cell == nil) {
        cell = [[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, 500, 30)];
        NSTextField *text = [NSTextField labelWithString:@""];
        text.tag = 100;
        text.translatesAutoresizingMaskIntoConstraints = NO;
        [cell addSubview:text];
        cell.identifier = @"RegionCell";
        [NSLayoutConstraint activateConstraints:@[
            [text.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:8],
            [text.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-8],
            [text.centerYAnchor constraintEqualToAnchor:cell.centerYAnchor]
        ]];
    }
    NSTextField *text = [cell viewWithTag:100];
    VartaRegion *region = self.filteredRegions[row];
    text.stringValue = [NSString stringWithFormat:@"%@  ·  %@", region.displayName, region.typeName];
    text.font = [NSFont systemFontOfSize:13 weight:region.type == VartaRegionTypeCommunity ? NSFontWeightRegular : NSFontWeightMedium];
    return cell;
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
    self.chooseButton.enabled = self.tableView.selectedRow >= 0;
}

- (void)controlTextDidChange:(NSNotification *)notification {
    NSString *query = self.searchField.stringValue;
    if (query.length == 0) {
        self.filteredRegions = [self sortedRegions:self.regions];
    } else {
        NSStringCompareOptions options = NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch;
        NSArray *matches = [self.regions filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(VartaRegion *region, NSDictionary *bindings) {
            (void)bindings;
            return [region.displayName rangeOfString:query options:options].location != NSNotFound || [region.ukrainianPath rangeOfString:query options:options].location != NSNotFound || [region.englishPath rangeOfString:query options:options].location != NSNotFound;
        }]];
        self.filteredRegions = [self sortedRegions:matches];
    }
    [self.tableView reloadData];
}

- (void)choose {
    NSInteger row = self.tableView.selectedRow;
    if (row < 0 || (NSUInteger)row >= self.filteredRegions.count) return;
    if (self.selection != nil) self.selection(self.filteredRegions[row]);
    [self close];
}

- (void)cancel { [self close]; }

@end
