#import "VartaRegionPickerController.h"
#import "VartaLocalization.h"

@interface VartaOutlineNode : NSObject
@property(nonatomic, strong) VartaRegion *region;
@property(nonatomic, strong) NSMutableArray<VartaOutlineNode *> *children;
@property(nonatomic, weak) VartaOutlineNode *parent;
@property(nonatomic, assign) BOOL isExpandable;
@end

@implementation VartaOutlineNode
- (instancetype)initWithRegion:(VartaRegion *)region {
    self = [super init];
    if (self) {
        _region = region;
        _children = [NSMutableArray array];
        _isExpandable = NO;
    }
    return self;
}
- (void)addChild:(VartaOutlineNode *)child {
    child.parent = self;
    [self.children addObject:child];
    _isExpandable = YES;
}
@end

@interface VartaRegionPickerController () <NSOutlineViewDataSource, NSOutlineViewDelegate, NSSearchFieldDelegate>
@property(nonatomic, strong) NSArray<VartaRegion *> *regions;
@property(nonatomic, strong) VartaOutlineNode *rootNode;
@property(nonatomic, strong) NSArray<VartaOutlineNode *> *allNodesFlat;
@property(nonatomic, strong) NSArray<VartaOutlineNode *> *searchResults;
@property(nonatomic, copy) VartaRegionSelection selection;
@property(nonatomic, strong) NSSearchField *searchField;
@property(nonatomic, strong) NSOutlineView *outlineView;
@property(nonatomic, strong) NSButton *chooseButton;
@property(nonatomic, strong) NSButton *expandAllButton;
@property(nonatomic, strong) NSButton *collapseAllButton;
@property(nonatomic, strong) NSTextField *contextLabel;
@property(nonatomic, assign) BOOL isSearching;
@property(nonatomic, assign) NSUInteger searchRequestToken;
@property(nonatomic, copy) NSArray<VartaOutlineNode *> *expandedNodesBeforeSearch;
@end

@implementation VartaRegionPickerController

- (instancetype)initWithRegions:(NSArray<VartaRegion *> *)regions selection:(VartaRegionSelection)selection {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 700, 550)
                                                    styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable)
                                                      backing:NSBackingStoreBuffered
                                                        defer:NO];
    window.minSize = NSMakeSize(550, 400);
    self = [super initWithWindow:window];
    if (self) {
        _regions = [regions copy];
        _selection = [selection copy];
        window.title = VartaString(@"selectRegion");
        [self buildTree];
        [self buildView];
    }
    return self;
}

- (void)buildTree {
    NSMutableDictionary<NSString *, VartaOutlineNode *> *nodesByID = [NSMutableDictionary dictionary];
    self.rootNode = [[VartaOutlineNode alloc] initWithRegion:nil];

    for (VartaRegion *region in self.regions) {
        nodesByID[region.regionID] = [[VartaOutlineNode alloc] initWithRegion:region];
    }

    for (VartaRegion *region in self.regions) {
        VartaOutlineNode *node = nodesByID[region.regionID];
        VartaOutlineNode *parentNode = region.parentID.length > 0 ? nodesByID[region.parentID] : self.rootNode;
        if (parentNode) {
            [parentNode addChild:node];
        } else {
            [self.rootNode addChild:node];
        }
    }

    [self sortNode:self.rootNode];
    self.allNodesFlat = [self flattenNodes:self.rootNode];
}

- (void)sortNode:(VartaOutlineNode *)node {
    [node.children sortUsingComparator:^NSComparisonResult(VartaOutlineNode *a, VartaOutlineNode *b) {
        return [a.region.displayName compare:b.region.displayName options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch];
    }];
    for (VartaOutlineNode *child in node.children) {
        [self sortNode:child];
    }
}

- (NSArray<VartaOutlineNode *> *)flattenNodes:(VartaOutlineNode *)node {
    NSMutableArray *flat = [NSMutableArray array];
    for (VartaOutlineNode *child in node.children) {
        [flat addObject:child];
        if (child.isExpandable) {
            [flat addObjectsFromArray:[self flattenNodes:child]];
        }
    }
    return flat;
}

- (void)buildView {
    NSView *content = self.window.contentView;
    content.wantsLayer = YES;

    NSTextField *title = [NSTextField labelWithString:VartaString(@"selectRegion")];
    title.font = [NSFont systemFontOfSize:18 weight:NSFontWeightSemibold];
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
    scrollView.hasHorizontalScroller = NO;
    scrollView.borderType = NSBezelBorder;
    scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:scrollView];

    self.outlineView = [[NSOutlineView alloc] init];
    self.outlineView.dataSource = self;
    self.outlineView.delegate = self;
    self.outlineView.floatsGroupRows = NO;
    self.outlineView.allowsMultipleSelection = NO;
    self.outlineView.rowHeight = 46;
    self.outlineView.headerView = nil;
    self.outlineView.columnAutoresizingStyle = NSTableViewLastColumnOnlyAutoresizingStyle;
    self.outlineView.indentationMarkerFollowsCell = YES;
    self.outlineView.indentationPerLevel = 18;

    NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"region"];
    column.title = VartaString(@"selectRegion");
    column.minWidth = 300;
    column.width = 550;
    [self.outlineView addTableColumn:column];
    self.outlineView.autoresizesOutlineColumn = YES;
    self.outlineView.outlineTableColumn = column;

    scrollView.documentView = self.outlineView;

    NSTextField *contextLabel = [NSTextField labelWithString:@""];
    contextLabel.textColor = NSColor.secondaryLabelColor;
    contextLabel.font = [NSFont systemFontOfSize:11];
    contextLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:contextLabel];
    self.contextLabel = contextLabel;

    self.chooseButton = [NSButton buttonWithTitle:VartaString(@"choose") target:self action:@selector(choose)];
    self.chooseButton.bezelStyle = NSBezelStyleRounded;
    self.chooseButton.keyEquivalent = @"\r";
    self.chooseButton.enabled = NO;
    self.chooseButton.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:self.chooseButton];

    NSButton *cancelButton = [NSButton buttonWithTitle:VartaString(@"cancel") target:self action:@selector(cancel)];
    cancelButton.bezelStyle = NSBezelStyleRounded;
    cancelButton.keyEquivalent = @"\e";
    cancelButton.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:cancelButton];

    NSButton *expandAllButton = [NSButton buttonWithTitle:VartaString(@"expandAll") target:self action:@selector(expandAll:)];
    expandAllButton.bezelStyle = NSBezelStyleTexturedRounded;
    expandAllButton.font = [NSFont systemFontOfSize:11];
    expandAllButton.translatesAutoresizingMaskIntoConstraints = NO;
    [expandAllButton setContentHuggingPriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationHorizontal];
    [content addSubview:expandAllButton];
    self.expandAllButton = expandAllButton;

    NSButton *collapseAllButton = [NSButton buttonWithTitle:VartaString(@"collapseAll") target:self action:@selector(collapseAll:)];
    collapseAllButton.bezelStyle = NSBezelStyleTexturedRounded;
    collapseAllButton.font = [NSFont systemFontOfSize:11];
    collapseAllButton.translatesAutoresizingMaskIntoConstraints = NO;
    [collapseAllButton setContentHuggingPriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationHorizontal];
    [content addSubview:collapseAllButton];
    self.collapseAllButton = collapseAllButton;

    [NSLayoutConstraint activateConstraints:@[
        [title.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:20],
        [title.topAnchor constraintEqualToAnchor:content.topAnchor constant:18],
        [help.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [help.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-20],
        [help.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:6],
        [self.searchField.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [self.searchField.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-20],
        [self.searchField.topAnchor constraintEqualToAnchor:help.bottomAnchor constant:14],
        [scrollView.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [scrollView.trailingAnchor constraintEqualToAnchor:self.searchField.trailingAnchor],
        [scrollView.topAnchor constraintEqualToAnchor:self.searchField.bottomAnchor constant:8],
        [scrollView.bottomAnchor constraintEqualToAnchor:self.contextLabel.topAnchor constant:-8],
        [self.contextLabel.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [self.contextLabel.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-20],
        [self.contextLabel.bottomAnchor constraintEqualToAnchor:self.chooseButton.topAnchor constant:-12],
        [expandAllButton.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [expandAllButton.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-16],
        [collapseAllButton.leadingAnchor constraintEqualToAnchor:expandAllButton.trailingAnchor constant:8],
        [collapseAllButton.bottomAnchor constraintEqualToAnchor:expandAllButton.bottomAnchor],
        [collapseAllButton.trailingAnchor constraintLessThanOrEqualToAnchor:cancelButton.leadingAnchor constant:-16],
        [self.chooseButton.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-20],
        [cancelButton.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-16],
        [cancelButton.trailingAnchor constraintEqualToAnchor:self.chooseButton.leadingAnchor constant:-10],
        [self.chooseButton.bottomAnchor constraintEqualToAnchor:cancelButton.bottomAnchor],
        [self.chooseButton.widthAnchor constraintGreaterThanOrEqualToConstant:90]
    ]];

    [self.outlineView registerForDraggedTypes:@[]];
    [self.outlineView setTarget:self];
    [self.outlineView setDoubleAction:@selector(choose)];
}

- (void)updateContextLabel {
    if (self.outlineView.selectedRow >= 0) {
        id item = [self.outlineView itemAtRow:self.outlineView.selectedRow];
        if (item) {
            VartaOutlineNode *node = item;
            VartaOutlineNode *topLevel = node;
            while (topLevel && topLevel.parent && topLevel.parent != self.rootNode) {
                topLevel = topLevel.parent;
            }
            if (topLevel && topLevel.region) {
                self.contextLabel.stringValue = topLevel.region.displayName;
            } else {
                self.contextLabel.stringValue = @"";
            }
        } else {
            self.contextLabel.stringValue = @"";
        }
    } else {
        self.contextLabel.stringValue = @"";
    }
}

#pragma mark - NSOutlineViewDataSource

- (NSInteger)outlineView:(NSOutlineView *)outlineView numberOfChildrenOfItem:(id)item {
    if (self.isSearching) {
        if (item == nil) return (NSInteger)self.searchResults.count;
        return 0; // Flat list in search mode
    }
    if (item == nil) return self.rootNode.children.count;
    VartaOutlineNode *node = item;
    // NSOutlineView owns expansion state; the data source always exposes children.
    return (NSInteger)node.children.count;
}

- (id)outlineView:(NSOutlineView *)outlineView child:(NSInteger)index ofItem:(id)item {
    if (self.isSearching) {
        if (item == nil) return self.searchResults[index];
        return nil;
    }
    if (item == nil) return self.rootNode.children[index];
    VartaOutlineNode *node = item;
    return node.children[index];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView isItemExpandable:(id)item {
    if (self.isSearching) return NO;
    VartaOutlineNode *node = item;
    return node.isExpandable;
}

#pragma mark - NSOutlineViewDelegate

- (NSView *)outlineView:(NSOutlineView *)outlineView viewForTableColumn:(NSTableColumn *)tableColumn item:(id)item {
    VartaOutlineNode *node = item;
    VartaRegion *region = node.region;
    NSTableCellView *cell = [outlineView makeViewWithIdentifier:@"RegionCell" owner:self];
    if (cell == nil) {
        cell = [[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, 500, 28)];
        cell.identifier = @"RegionCell";
        NSTextField *text = [NSTextField labelWithString:@""];
        text.tag = 100;
        text.lineBreakMode = NSLineBreakByTruncatingTail;
        text.translatesAutoresizingMaskIntoConstraints = NO;
        [cell addSubview:text];
        cell.textField = text;

        NSTextField *typeBadge = [NSTextField labelWithString:@""];
        typeBadge.tag = 101;
        typeBadge.font = [NSFont systemFontOfSize:10 weight:NSFontWeightMedium];
        typeBadge.textColor = NSColor.tertiaryLabelColor;
        typeBadge.translatesAutoresizingMaskIntoConstraints = NO;
        [typeBadge setContentCompressionResistancePriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
        [cell addSubview:typeBadge];

        NSTextField *subtitle = [NSTextField labelWithString:@""];
        subtitle.tag = 102;
        subtitle.font = [NSFont systemFontOfSize:11];
        subtitle.textColor = NSColor.secondaryLabelColor;
        subtitle.lineBreakMode = NSLineBreakByTruncatingTail;
        subtitle.translatesAutoresizingMaskIntoConstraints = NO;
        [cell addSubview:subtitle];
        [NSLayoutConstraint activateConstraints:@[
            [subtitle.leadingAnchor constraintEqualToAnchor:text.leadingAnchor],
            [subtitle.topAnchor constraintEqualToAnchor:text.bottomAnchor constant:3],
            [subtitle.trailingAnchor constraintLessThanOrEqualToAnchor:typeBadge.leadingAnchor constant:-12],
            [text.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:8],
            [text.topAnchor constraintEqualToAnchor:cell.topAnchor constant:6],
            [typeBadge.leadingAnchor constraintGreaterThanOrEqualToAnchor:text.trailingAnchor constant:12],
            [typeBadge.centerYAnchor constraintEqualToAnchor:cell.centerYAnchor],
            [typeBadge.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-12]
        ]];
    }
    NSTextField *text = [cell viewWithTag:100];
    NSTextField *typeBadge = [cell viewWithTag:101];

    text.stringValue = [self titleForRegion:region];
    text.toolTip = region.displayName;
    text.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    typeBadge.stringValue = region.typeName;
    typeBadge.textColor = NSColor.secondaryLabelColor;
    NSTextField *subtitle = [cell viewWithTag:102];
    NSMutableArray<NSString *> *ancestors = [NSMutableArray array];
    for (VartaOutlineNode *parent = node.parent; parent.region != nil; parent = parent.parent) {
        [ancestors insertObject:[self titleForRegion:parent.region] atIndex:0];
    }
    subtitle.stringValue = ancestors.count > 0 ? [ancestors componentsJoinedByString:@" › "] : region.typeName;
    subtitle.toolTip = subtitle.stringValue;

    return cell;
}

- (void)outlineViewSelectionDidChange:(NSNotification *)notification {
    self.chooseButton.enabled = self.outlineView.selectedRow >= 0;
    [self updateContextLabel];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView shouldSelectItem:(id)item {
    VartaOutlineNode *node = item;
    return node.region != nil;
}

#pragma mark - NSSearchFieldDelegate

- (void)controlTextDidChange:(NSNotification *)notification {
    NSString *query = [self.searchField.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (query.length == 0) {
        [self exitSearchMode];
        return;
    }
    [self enterSearchMode];
    [self performSearchWithQuery:query];
}

- (void)enterSearchMode {
    if (self.isSearching) return;
    NSMutableArray<VartaOutlineNode *> *expandedNodes = [NSMutableArray array];
    for (VartaOutlineNode *node in self.allNodesFlat) {
        if ([self.outlineView isItemExpanded:node]) [expandedNodes addObject:node];
    }
    self.expandedNodesBeforeSearch = expandedNodes;
    [self.outlineView collapseItem:nil collapseChildren:YES];
    self.isSearching = YES;
    self.expandAllButton.hidden = YES;
    self.collapseAllButton.hidden = YES;
    self.expandAllButton.enabled = NO;
    self.collapseAllButton.enabled = NO;
    self.searchResults = @[];
    [self.outlineView deselectAll:nil];
    [self.outlineView reloadData];
}

- (void)exitSearchMode {
    self.searchRequestToken += 1;
    if (!self.isSearching) return;
    [self.outlineView deselectAll:nil];
    self.isSearching = NO;
    self.expandAllButton.hidden = NO;
    self.collapseAllButton.hidden = NO;
    self.expandAllButton.enabled = YES;
    self.collapseAllButton.enabled = YES;
    self.searchResults = @[];
    [self.outlineView reloadData];
    for (VartaOutlineNode *node in self.expandedNodesBeforeSearch) {
        [self.outlineView expandItem:node];
    }
    self.expandedNodesBeforeSearch = nil;
    [self updateContextLabel];
}

- (void)performSearchWithQuery:(NSString *)query {
    NSString *searchQuery = [query copy];
    NSUInteger token = ++self.searchRequestToken;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSStringCompareOptions options = NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch;
        NSMutableArray<VartaOutlineNode *> *matches = [NSMutableArray array];

        for (VartaOutlineNode *node in self.allNodesFlat) {
            if ([node.region.ukrainianPath rangeOfString:searchQuery options:options].location != NSNotFound ||
                [node.region.englishPath rangeOfString:searchQuery options:options].location != NSNotFound) {
                [matches addObject:node];
            }
        }

        // Sort on background, then update UI on main
        [matches sortUsingComparator:^NSComparisonResult(VartaOutlineNode *a, VartaOutlineNode *b) {
            NSInteger rankA = [self rankForNode:a query:searchQuery];
            NSInteger rankB = [self rankForNode:b query:searchQuery];
            if (rankA != rankB) return rankA < rankB ? NSOrderedAscending : NSOrderedDescending;
            return [a.region.shortDisplayName compare:b.region.shortDisplayName options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch];
        }];

        dispatch_async(dispatch_get_main_queue(), ^{
            // An older query may finish after a newer one, or after search closes.
            if (!self.isSearching || token != self.searchRequestToken) return;
            [self.outlineView deselectAll:nil];
            self.searchResults = [matches copy];
            [self.outlineView reloadData];
            [self updateContextLabel];
        });
    });
}

// Remove the city prefix for presentation and matching ("m. Kyiv" → "Kyiv").
- (NSString *)titleForRegion:(VartaRegion *)region {
    NSString *name = region.shortDisplayName;
    for (NSString *prefix in @[@"м. ", @"м.", @"m. ", @"m."]) {
        if ([name hasPrefix:prefix]) return [[name substringFromIndex:prefix.length] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    }
    return name;
}

- (NSInteger)rankForNode:(VartaOutlineNode *)node query:(NSString *)query {
    NSStringCompareOptions options = NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch;
    // Search both languages regardless of the interface language.
    for (NSString *rawName in @[node.region.ukrainianName, node.region.englishName]) {
        NSString *name = rawName;
        for (NSString *prefix in @[@"м. ", @"м.", @"m. ", @"m."]) {
            if ([name hasPrefix:prefix]) name = [name substringFromIndex:prefix.length];
        }
        if ([name compare:query options:options] == NSOrderedSame) return 0;
    }
    for (NSString *name in @[node.region.ukrainianName, node.region.englishName]) {
        NSRange match = [name rangeOfString:query options:options];
        if (match.location != NSNotFound) return match.location == 0 ? 10 : 20;
    }
    return 100; // Ancestry-only matches follow every direct name match.
}


#pragma mark - Actions

- (void)expandAll:(id)sender {
    if (self.isSearching) return;
    [self.outlineView expandItem:nil expandChildren:YES];
}

- (void)collapseAll:(id)sender {
    if (self.isSearching) return;
    [self.outlineView collapseItem:nil collapseChildren:YES];
}

- (void)choose {
    NSInteger row = self.outlineView.selectedRow;
    if (row < 0) return;
    id item = [self.outlineView itemAtRow:row];
    VartaOutlineNode *node = item;
    if (node && node.region && self.selection) {
        self.selection(node.region);
    }
    [self close];
}

- (void)cancel { [self close]; }

@end
