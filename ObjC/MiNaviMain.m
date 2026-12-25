// MiNavi v2.0 - Native ARM64 iOS Navigation App for iPhone + Xiaomi Mi Band 9 / Huawei Band 11
// v2.0 Upgrades:
// - Fixed off-by-one maneuver alignment & exact road-following Polyline distance
// - Wait for real GPS fix before calculating shared Google Maps routes (zero fake default origin!)
// - Auto-Reroute when off-route > 55m + Multi-engine routing (Google Routes TWO_WHEELER / OSRM / Apple)
// - 5 Watch Display Styles + 3 iPhone HUD Modes (Map Auto, Map Dark, Simple Big-Text HUD)
// - Multi-select distance alert milestones (500m / 300m / 200m / 100m / 50m / 30m) + Full Settings Screen

#import <UIKit/UIKit.h>
#import <MapKit/MapKit.h>
#import <CoreLocation/CoreLocation.h>
#import "MNSettings.h"
#import "MNRouting.h"
#import "MNSettingsVC.h"

@interface MNMainViewController : UIViewController <MKMapViewDelegate, CLLocationManagerDelegate, UITextFieldDelegate, MKLocalSearchCompleterDelegate, UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) MKMapView *mapView;
@property (nonatomic, strong) CLLocationManager *locManager;
@property (nonatomic, strong) CLLocation *userLocation;
@property (nonatomic, strong) MKLocalSearchCompleter *completer;
@property (nonatomic, strong) NSArray<MKLocalSearchCompletion *> *suggestions;

// Pending Google Share while waiting for real GPS fix!
@property (nonatomic, copy) NSString *pendingShareText;
@property (nonatomic, assign) BOOL pendingShareAutoStart;
@property (nonatomic, strong) NSTimer *gpsWaitTimer;

// UI Containers
@property (nonatomic, strong) UIView *searchPanel;
@property (nonatomic, strong) UITextField *searchField;
@property (nonatomic, strong) UITableView *suggestTable;
@property (nonatomic, strong) UISegmentedControl *modeControl;
@property (nonatomic, strong) UIScrollView *savedScroll;

@property (nonatomic, strong) UIView *previewCard;
@property (nonatomic, strong) UILabel *previewTitleLbl;
@property (nonatomic, strong) UILabel *previewMetaLbl;
@property (nonatomic, strong) UILabel *previewEngineLbl;

@property (nonatomic, strong) UIView *navTopHUD;
@property (nonatomic, strong) UIImageView *hudArrowImg;
@property (nonatomic, strong) UILabel *hudDistLbl;
@property (nonatomic, strong) UILabel *hudStreetLbl;
@property (nonatomic, strong) UILabel *hudNextLbl;

// Full-screen Simple Big-Text Driving HUD (for MNPhoneHUDSimpleBigText mode!)
@property (nonatomic, strong) UIView *simpleHUDView;
@property (nonatomic, strong) UIImageView *simpleArrowImg;
@property (nonatomic, strong) UILabel *simpleDistLbl;
@property (nonatomic, strong) UILabel *simpleStreetLbl;
@property (nonatomic, strong) UILabel *simpleNextLbl;
@property (nonatomic, strong) UILabel *simpleSpeedLbl;

@property (nonatomic, strong) UIView *navBottomBar;
@property (nonatomic, strong) UILabel *navEtaLbl;
@property (nonatomic, strong) UILabel *navRemainLbl;
@property (nonatomic, strong) UILabel *speedLbl;
@property (nonatomic, strong) UIButton *voiceBtn;
@property (nonatomic, strong) UIButton *hudModeBtn;
@property (nonatomic, strong) UIButton *stepsBtn;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UILabel *statusToastLbl;

// Active Route & Tracking State
@property (nonatomic, assign) MNTransportMode transportMode;
@property (nonatomic, strong) MNCalculatedRoute *activeRoute;
@property (nonatomic, strong) NSArray<CLLocation *> *activeWaypoints;
@property (nonatomic, assign) BOOL isNavigating;
@property (nonatomic, assign) BOOL isSimulating;
@property (nonatomic, assign) NSInteger activeManeuverIdx;
@property (nonatomic, assign) NSInteger lastMatchedVertex;
@property (nonatomic, strong) NSMutableSet<NSNumber *> *firedMilestones;
@property (nonatomic, assign) NSInteger offRouteStrikes;
@property (nonatomic, strong) NSDate *lastRerouteDate;
@property (nonatomic, assign) BOOL isRerouting;
@property (nonatomic, assign) NSInteger currentSpeedKmh;

// Sofa Simulator
@property (nonatomic, strong) NSTimer *simTimer;
@property (nonatomic, strong) NSArray<CLLocation *> *simLocations;
@property (nonatomic, assign) NSInteger simIdx;

- (void)handleIncomingShareText:(NSString *)text autoStart:(BOOL)autoStart;
@end

@implementation MNMainViewController

- (UIColor *)emerald {
    return [UIColor colorWithRed:0.082 green:0.502 blue:0.239 alpha:1.0];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.transportMode = MNTransportMotorbike;
    self.lastRerouteDate = [NSDate distantPast];
    self.firedMilestones = [NSMutableSet set];

    [self setupMap];
    [self setupLocationAndCompleter];
    [self setupSearchUI];
    [self setupPreviewCard];
    [self setupActiveNavUI];
    [self setupSimpleBigHUD];
    [self setupFloatingButtons];
    [self applyAppearanceFromSettings];
    [self reloadSavedChips];

    [[MNNotificationManager shared] requestPermission];
}

- (void)applyAppearanceFromSettings {
    MNSettings *cfg = [MNSettings shared];
    if (cfg.phoneHUDMode == MNPhoneHUDMapDark) {
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    } else if (cfg.phoneHUDMode == MNPhoneHUDMapAuto) {
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    } else {
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    }
    self.simpleHUDView.hidden = !(self.isNavigating && cfg.phoneHUDMode == MNPhoneHUDSimpleBigText);
    self.navTopHUD.hidden = !(self.isNavigating && cfg.phoneHUDMode != MNPhoneHUDSimpleBigText);
    [self refreshVoiceButtonIcon];
}

- (void)setupMap {
    self.mapView = [[MKMapView alloc] initWithFrame:self.view.bounds];
    self.mapView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.mapView.delegate = self;
    self.mapView.showsUserLocation = YES;
    self.mapView.showsTraffic = YES;
    self.mapView.showsCompass = YES;
    MKCoordinateRegion vn = MKCoordinateRegionMakeWithDistance(CLLocationCoordinate2DMake(16.047079, 108.206230), 1200000, 1200000);
    [self.mapView setRegion:vn animated:NO];
    [self.view addSubview:self.mapView];
}

- (void)setupLocationAndCompleter {
    self.locManager = [[CLLocationManager alloc] init];
    self.locManager.delegate = self;
    self.locManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation;
    self.locManager.distanceFilter = 4.0;
    [self.locManager requestAlwaysAuthorization];
    [self.locManager startUpdatingLocation];

    self.completer = [[MKLocalSearchCompleter alloc] init];
    self.completer.delegate = self;
    self.completer.resultTypes = MKLocalSearchCompleterResultTypeAddress | MKLocalSearchCompleterResultTypePointOfInterest;
}

- (void)setupSearchUI {
    self.searchPanel = [[UIView alloc] init];
    self.searchPanel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.searchPanel];

    UIView *barBox = [[UIView alloc] init];
    barBox.translatesAutoresizingMaskIntoConstraints = NO;
    barBox.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    barBox.layer.cornerRadius = 14;
    barBox.layer.shadowColor = [UIColor blackColor].CGColor;
    barBox.layer.shadowOpacity = 0.14;
    barBox.layer.shadowRadius = 6;
    barBox.layer.shadowOffset = CGSizeMake(0, 3);
    [self.searchPanel addSubview:barBox];

    self.searchField = [[UITextField alloc] init];
    self.searchField.translatesAutoresizingMaskIntoConstraints = NO;
    self.searchField.placeholder = @"Tìm nơi đến hoặc dán link Google Maps...";
    self.searchField.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    self.searchField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.searchField.returnKeyType = UIReturnKeySearch;
    self.searchField.delegate = self;
    [self.searchField addTarget:self action:@selector(onSearchTextChanged) forControlEvents:UIControlEventEditingChanged];
    [barBox addSubview:self.searchField];

    UIButton *settingsBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    settingsBtn.translatesAutoresizingMaskIntoConstraints = NO;
    settingsBtn.backgroundColor = [self emerald];
    settingsBtn.tintColor = [UIColor whiteColor];
    settingsBtn.layer.cornerRadius = 14;
    [settingsBtn setImage:[UIImage systemImageNamed:@"gearshape.fill"] forState:UIControlStateNormal];
    [settingsBtn addTarget:self action:@selector(openFullSettings) forControlEvents:UIControlEventTouchUpInside];
    [self.searchPanel addSubview:settingsBtn];

    self.modeControl = [[UISegmentedControl alloc] initWithItems:@[@"🛵 Xe máy", @"🚗 Ô tô", @"🚶 Đi bộ"]];
    self.modeControl.translatesAutoresizingMaskIntoConstraints = NO;
    self.modeControl.selectedSegmentIndex = 0;
    self.modeControl.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    [self.modeControl addTarget:self action:@selector(onModeChanged) forControlEvents:UIControlEventValueChanged];
    [self.searchPanel addSubview:self.modeControl];

    UIButton *pasteBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    pasteBtn.translatesAutoresizingMaskIntoConstraints = NO;
    pasteBtn.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    pasteBtn.layer.cornerRadius = 14;
    [pasteBtn setTitle:@"📋 Dán link Google / Zalo" forState:UIControlStateNormal];
    [pasteBtn setTitleColor:[self emerald] forState:UIControlStateNormal];
    pasteBtn.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [pasteBtn addTarget:self action:@selector(onPasteLinkTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.searchPanel addSubview:pasteBtn];

    UIButton *testQuickBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    testQuickBtn.translatesAutoresizingMaskIntoConstraints = NO;
    testQuickBtn.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    testQuickBtn.layer.cornerRadius = 14;
    [testQuickBtn setTitle:@"⌚ Cài đặt & Test" forState:UIControlStateNormal];
    [testQuickBtn setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
    testQuickBtn.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [testQuickBtn addTarget:self action:@selector(openFullSettings) forControlEvents:UIControlEventTouchUpInside];
    [self.searchPanel addSubview:testQuickBtn];

    self.savedScroll = [[UIScrollView alloc] init];
    self.savedScroll.translatesAutoresizingMaskIntoConstraints = NO;
    self.savedScroll.showsHorizontalScrollIndicator = NO;
    [self.searchPanel addSubview:self.savedScroll];

    self.suggestTable = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.suggestTable.translatesAutoresizingMaskIntoConstraints = NO;
    self.suggestTable.layer.cornerRadius = 14;
    self.suggestTable.hidden = YES;
    self.suggestTable.dataSource = self;
    self.suggestTable.delegate = self;
    [self.view addSubview:self.suggestTable];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.searchPanel.topAnchor constraintEqualToAnchor:safe.topAnchor constant:6],
        [self.searchPanel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [self.searchPanel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12],

        [barBox.topAnchor constraintEqualToAnchor:self.searchPanel.topAnchor],
        [barBox.leadingAnchor constraintEqualToAnchor:self.searchPanel.leadingAnchor],
        [barBox.trailingAnchor constraintEqualToAnchor:settingsBtn.leadingAnchor constant:-8],
        [barBox.heightAnchor constraintEqualToConstant:46],

        [self.searchField.leadingAnchor constraintEqualToAnchor:barBox.leadingAnchor constant:12],
        [self.searchField.trailingAnchor constraintEqualToAnchor:barBox.trailingAnchor constant:-8],
        [self.searchField.centerYAnchor constraintEqualToAnchor:barBox.centerYAnchor],

        [settingsBtn.topAnchor constraintEqualToAnchor:self.searchPanel.topAnchor],
        [settingsBtn.trailingAnchor constraintEqualToAnchor:self.searchPanel.trailingAnchor],
        [settingsBtn.widthAnchor constraintEqualToConstant:46],
        [settingsBtn.heightAnchor constraintEqualToConstant:46],

        [self.modeControl.topAnchor constraintEqualToAnchor:barBox.bottomAnchor constant:8],
        [self.modeControl.leadingAnchor constraintEqualToAnchor:self.searchPanel.leadingAnchor],
        [self.modeControl.trailingAnchor constraintEqualToAnchor:self.searchPanel.trailingAnchor],
        [self.modeControl.heightAnchor constraintEqualToConstant:32],

        [pasteBtn.topAnchor constraintEqualToAnchor:self.modeControl.bottomAnchor constant:8],
        [pasteBtn.leadingAnchor constraintEqualToAnchor:self.searchPanel.leadingAnchor],
        [pasteBtn.heightAnchor constraintEqualToConstant:32],
        [pasteBtn.widthAnchor constraintEqualToConstant:192],

        [testQuickBtn.topAnchor constraintEqualToAnchor:pasteBtn.topAnchor],
        [testQuickBtn.leadingAnchor constraintEqualToAnchor:pasteBtn.trailingAnchor constant:8],
        [testQuickBtn.heightAnchor constraintEqualToConstant:32],
        [testQuickBtn.widthAnchor constraintEqualToConstant:130],

        [self.savedScroll.topAnchor constraintEqualToAnchor:pasteBtn.bottomAnchor constant:6],
        [self.savedScroll.leadingAnchor constraintEqualToAnchor:self.searchPanel.leadingAnchor],
        [self.savedScroll.trailingAnchor constraintEqualToAnchor:self.searchPanel.trailingAnchor],
        [self.savedScroll.heightAnchor constraintEqualToConstant:34],
        [self.savedScroll.bottomAnchor constraintEqualToAnchor:self.searchPanel.bottomAnchor],

        [self.suggestTable.topAnchor constraintEqualToAnchor:barBox.bottomAnchor constant:6],
        [self.suggestTable.leadingAnchor constraintEqualToAnchor:self.searchPanel.leadingAnchor],
        [self.suggestTable.trailingAnchor constraintEqualToAnchor:self.searchPanel.trailingAnchor],
        [self.suggestTable.heightAnchor constraintEqualToConstant:250]
    ]];
}

- (void)setupPreviewCard {
    self.previewCard = [[UIView alloc] init];
    self.previewCard.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewCard.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    self.previewCard.layer.cornerRadius = 22;
    self.previewCard.layer.shadowColor = [UIColor blackColor].CGColor;
    self.previewCard.layer.shadowOpacity = 0.18;
    self.previewCard.layer.shadowRadius = 10;
    self.previewCard.hidden = YES;
    [self.view addSubview:self.previewCard];

    self.previewTitleLbl = [[UILabel alloc] init];
    self.previewTitleLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewTitleLbl.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    self.previewTitleLbl.numberOfLines = 2;
    [self.previewCard addSubview:self.previewTitleLbl];

    self.previewMetaLbl = [[UILabel alloc] init];
    self.previewMetaLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewMetaLbl.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    self.previewMetaLbl.textColor = [self emerald];
    [self.previewCard addSubview:self.previewMetaLbl];

    self.previewEngineLbl = [[UILabel alloc] init];
    self.previewEngineLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewEngineLbl.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.previewEngineLbl.textColor = [UIColor secondaryLabelColor];
    [self.previewCard addSubview:self.previewEngineLbl];

    UIButton *listBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    listBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [listBtn setImage:[UIImage systemImageNamed:@"list.bullet.circle.fill"] forState:UIControlStateNormal];
    listBtn.tintColor = [self emerald];
    [listBtn addTarget:self action:@selector(showUpcomingTurnsSheet) forControlEvents:UIControlEventTouchUpInside];
    [self.previewCard addSubview:listBtn];

    UIButton *saveBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    saveBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [saveBtn setImage:[UIImage systemImageNamed:@"star.circle.fill"] forState:UIControlStateNormal];
    saveBtn.tintColor = [UIColor systemOrangeColor];
    [saveBtn addTarget:self action:@selector(onSavePlaceTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.previewCard addSubview:saveBtn];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    closeBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [closeBtn setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
    closeBtn.tintColor = [UIColor secondaryLabelColor];
    [closeBtn addTarget:self action:@selector(clearRoute) forControlEvents:UIControlEventTouchUpInside];
    [self.previewCard addSubview:closeBtn];

    UIButton *simBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    simBtn.translatesAutoresizingMaskIntoConstraints = NO;
    simBtn.backgroundColor = [[self emerald] colorWithAlphaComponent:0.14];
    [simBtn setTitle:@"⌚ Thử lên Band" forState:UIControlStateNormal];
    [simBtn setTitleColor:[self emerald] forState:UIControlStateNormal];
    simBtn.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    simBtn.layer.cornerRadius = 14;
    [simBtn addTarget:self action:@selector(startSimulation) forControlEvents:UIControlEventTouchUpInside];
    [self.previewCard addSubview:simBtn];

    UIButton *goBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    goBtn.translatesAutoresizingMaskIntoConstraints = NO;
    goBtn.backgroundColor = [self emerald];
    [goBtn setTitle:@"▶  BẮT ĐẦU DẪN ĐƯỜNG" forState:UIControlStateNormal];
    [goBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    goBtn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
    goBtn.layer.cornerRadius = 14;
    [goBtn addTarget:self action:@selector(startRealNavigation) forControlEvents:UIControlEventTouchUpInside];
    [self.previewCard addSubview:goBtn];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.previewCard.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [self.previewCard.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12],
        [self.previewCard.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-8],

        [self.previewTitleLbl.topAnchor constraintEqualToAnchor:self.previewCard.topAnchor constant:14],
        [self.previewTitleLbl.leadingAnchor constraintEqualToAnchor:self.previewCard.leadingAnchor constant:16],
        [self.previewTitleLbl.trailingAnchor constraintEqualToAnchor:listBtn.leadingAnchor constant:-6],

        [listBtn.topAnchor constraintEqualToAnchor:self.previewCard.topAnchor constant:12],
        [listBtn.trailingAnchor constraintEqualToAnchor:saveBtn.leadingAnchor constant:-4],
        [listBtn.widthAnchor constraintEqualToConstant:32],
        [listBtn.heightAnchor constraintEqualToConstant:32],

        [saveBtn.topAnchor constraintEqualToAnchor:self.previewCard.topAnchor constant:12],
        [saveBtn.trailingAnchor constraintEqualToAnchor:closeBtn.leadingAnchor constant:-4],
        [saveBtn.widthAnchor constraintEqualToConstant:32],
        [saveBtn.heightAnchor constraintEqualToConstant:32],

        [closeBtn.topAnchor constraintEqualToAnchor:self.previewCard.topAnchor constant:12],
        [closeBtn.trailingAnchor constraintEqualToAnchor:self.previewCard.trailingAnchor constant:-12],
        [closeBtn.widthAnchor constraintEqualToConstant:32],
        [closeBtn.heightAnchor constraintEqualToConstant:32],

        [self.previewMetaLbl.topAnchor constraintEqualToAnchor:self.previewTitleLbl.bottomAnchor constant:4],
        [self.previewMetaLbl.leadingAnchor constraintEqualToAnchor:self.previewCard.leadingAnchor constant:16],
        [self.previewMetaLbl.trailingAnchor constraintEqualToAnchor:self.previewCard.trailingAnchor constant:-16],

        [self.previewEngineLbl.topAnchor constraintEqualToAnchor:self.previewMetaLbl.bottomAnchor constant:2],
        [self.previewEngineLbl.leadingAnchor constraintEqualToAnchor:self.previewCard.leadingAnchor constant:16],
        [self.previewEngineLbl.trailingAnchor constraintEqualToAnchor:self.previewCard.trailingAnchor constant:-16],

        [simBtn.topAnchor constraintEqualToAnchor:self.previewEngineLbl.bottomAnchor constant:12],
        [simBtn.leadingAnchor constraintEqualToAnchor:self.previewCard.leadingAnchor constant:16],
        [simBtn.widthAnchor constraintEqualToConstant:132],
        [simBtn.heightAnchor constraintEqualToConstant:48],
        [simBtn.bottomAnchor constraintEqualToAnchor:self.previewCard.bottomAnchor constant:-14],

        [goBtn.topAnchor constraintEqualToAnchor:simBtn.topAnchor],
        [goBtn.leadingAnchor constraintEqualToAnchor:simBtn.trailingAnchor constant:10],
        [goBtn.trailingAnchor constraintEqualToAnchor:self.previewCard.trailingAnchor constant:-16],
        [goBtn.heightAnchor constraintEqualToConstant:48]
    ]];
}

- (void)setupActiveNavUI {
    self.navTopHUD = [[UIView alloc] init];
    self.navTopHUD.translatesAutoresizingMaskIntoConstraints = NO;
    self.navTopHUD.backgroundColor = [self emerald];
    self.navTopHUD.layer.cornerRadius = 20;
    self.navTopHUD.hidden = YES;
    [self.view addSubview:self.navTopHUD];

    self.hudArrowImg = [[UIImageView alloc] init];
    self.hudArrowImg.translatesAutoresizingMaskIntoConstraints = NO;
    self.hudArrowImg.tintColor = [UIColor whiteColor];
    self.hudArrowImg.contentMode = UIViewContentModeScaleAspectFit;
    [self.navTopHUD addSubview:self.hudArrowImg];

    self.hudDistLbl = [[UILabel alloc] init];
    self.hudDistLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.hudDistLbl.font = [UIFont systemFontOfSize:30 weight:UIFontWeightHeavy];
    self.hudDistLbl.textColor = [UIColor whiteColor];
    [self.navTopHUD addSubview:self.hudDistLbl];

    self.hudStreetLbl = [[UILabel alloc] init];
    self.hudStreetLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.hudStreetLbl.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    self.hudStreetLbl.textColor = [UIColor colorWithWhite:1.0 alpha:0.95];
    self.hudStreetLbl.numberOfLines = 2;
    [self.navTopHUD addSubview:self.hudStreetLbl];

    self.hudNextLbl = [[UILabel alloc] init];
    self.hudNextLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.hudNextLbl.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.hudNextLbl.textColor = [UIColor colorWithWhite:1.0 alpha:0.88];
    [self.navTopHUD addSubview:self.hudNextLbl];

    self.navBottomBar = [[UIView alloc] init];
    self.navBottomBar.translatesAutoresizingMaskIntoConstraints = NO;
    self.navBottomBar.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    self.navBottomBar.layer.cornerRadius = 22;
    self.navBottomBar.hidden = YES;
    [self.view addSubview:self.navBottomBar];

    self.navEtaLbl = [[UILabel alloc] init];
    self.navEtaLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.navEtaLbl.font = [UIFont systemFontOfSize:22 weight:UIFontWeightBold];
    self.navEtaLbl.textColor = [self emerald];
    [self.navBottomBar addSubview:self.navEtaLbl];

    self.navRemainLbl = [[UILabel alloc] init];
    self.navRemainLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.navRemainLbl.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.navRemainLbl.textColor = [UIColor secondaryLabelColor];
    [self.navBottomBar addSubview:self.navRemainLbl];

    UIButton *stopBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    stopBtn.translatesAutoresizingMaskIntoConstraints = NO;
    stopBtn.backgroundColor = [UIColor systemRedColor];
    [stopBtn setTitle:@"Kết thúc" forState:UIControlStateNormal];
    [stopBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    stopBtn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
    stopBtn.layer.cornerRadius = 14;
    [stopBtn addTarget:self action:@selector(stopNavigation) forControlEvents:UIControlEventTouchUpInside];
    [self.navBottomBar addSubview:stopBtn];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.navTopHUD.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
        [self.navTopHUD.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [self.navTopHUD.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12],

        [self.hudArrowImg.leadingAnchor constraintEqualToAnchor:self.navTopHUD.leadingAnchor constant:16],
        [self.hudArrowImg.topAnchor constraintEqualToAnchor:self.navTopHUD.topAnchor constant:18],
        [self.hudArrowImg.widthAnchor constraintEqualToConstant:48],
        [self.hudArrowImg.heightAnchor constraintEqualToConstant:48],

        [self.hudDistLbl.topAnchor constraintEqualToAnchor:self.navTopHUD.topAnchor constant:14],
        [self.hudDistLbl.leadingAnchor constraintEqualToAnchor:self.hudArrowImg.trailingAnchor constant:14],
        [self.hudDistLbl.trailingAnchor constraintEqualToAnchor:self.navTopHUD.trailingAnchor constant:-16],

        [self.hudStreetLbl.topAnchor constraintEqualToAnchor:self.hudDistLbl.bottomAnchor constant:2],
        [self.hudStreetLbl.leadingAnchor constraintEqualToAnchor:self.hudDistLbl.leadingAnchor],
        [self.hudStreetLbl.trailingAnchor constraintEqualToAnchor:self.navTopHUD.trailingAnchor constant:-16],

        [self.hudNextLbl.topAnchor constraintEqualToAnchor:self.hudStreetLbl.bottomAnchor constant:8],
        [self.hudNextLbl.leadingAnchor constraintEqualToAnchor:self.navTopHUD.leadingAnchor constant:16],
        [self.hudNextLbl.trailingAnchor constraintEqualToAnchor:self.navTopHUD.trailingAnchor constant:-16],
        [self.hudNextLbl.bottomAnchor constraintEqualToAnchor:self.navTopHUD.bottomAnchor constant:-12],

        [self.navBottomBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [self.navBottomBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12],
        [self.navBottomBar.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-8],

        [self.navEtaLbl.topAnchor constraintEqualToAnchor:self.navBottomBar.topAnchor constant:14],
        [self.navEtaLbl.leadingAnchor constraintEqualToAnchor:self.navBottomBar.leadingAnchor constant:16],
        [self.navRemainLbl.topAnchor constraintEqualToAnchor:self.navEtaLbl.bottomAnchor constant:2],
        [self.navRemainLbl.leadingAnchor constraintEqualToAnchor:self.navBottomBar.leadingAnchor constant:16],
        [self.navRemainLbl.bottomAnchor constraintEqualToAnchor:self.navBottomBar.bottomAnchor constant:-14],

        [stopBtn.centerYAnchor constraintEqualToAnchor:self.navBottomBar.centerYAnchor],
        [stopBtn.trailingAnchor constraintEqualToAnchor:self.navBottomBar.trailingAnchor constant:-16],
        [stopBtn.widthAnchor constraintEqualToConstant:104],
        [stopBtn.heightAnchor constraintEqualToConstant:44]
    ]];
}

// ============================================================================
// Simple Big-Text Driving HUD (High-Contrast Giant Arrow & Meters on iPhone)
// ============================================================================
- (void)setupSimpleBigHUD {
    self.simpleHUDView = [[UIView alloc] init];
    self.simpleHUDView.translatesAutoresizingMaskIntoConstraints = NO;
    self.simpleHUDView.backgroundColor = [UIColor colorWithRed:0.05 green:0.06 blue:0.08 alpha:1.0];
    self.simpleHUDView.hidden = YES;
    [self.view insertSubview:self.simpleHUDView belowSubview:self.navBottomBar];

    self.simpleArrowImg = [[UIImageView alloc] init];
    self.simpleArrowImg.translatesAutoresizingMaskIntoConstraints = NO;
    self.simpleArrowImg.tintColor = [UIColor colorWithRed:0.25 green:0.92 blue:0.48 alpha:1.0];
    self.simpleArrowImg.contentMode = UIViewContentModeScaleAspectFit;
    [self.simpleHUDView addSubview:self.simpleArrowImg];

    self.simpleDistLbl = [[UILabel alloc] init];
    self.simpleDistLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.simpleDistLbl.font = [UIFont systemFontOfSize:58 weight:UIFontWeightBlack];
    self.simpleDistLbl.textColor = [UIColor whiteColor];
    self.simpleDistLbl.textAlignment = NSTextAlignmentCenter;
    [self.simpleHUDView addSubview:self.simpleDistLbl];

    self.simpleStreetLbl = [[UILabel alloc] init];
    self.simpleStreetLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.simpleStreetLbl.font = [UIFont systemFontOfSize:26 weight:UIFontWeightBold];
    self.simpleStreetLbl.textColor = [UIColor colorWithRed:1.0 green:0.85 blue:0.30 alpha:1.0];
    self.simpleStreetLbl.textAlignment = NSTextAlignmentCenter;
    self.simpleStreetLbl.numberOfLines = 3;
    [self.simpleHUDView addSubview:self.simpleStreetLbl];

    self.simpleNextLbl = [[UILabel alloc] init];
    self.simpleNextLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.simpleNextLbl.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    self.simpleNextLbl.textColor = [UIColor colorWithWhite:0.75 alpha:1.0];
    self.simpleNextLbl.textAlignment = NSTextAlignmentCenter;
    self.simpleNextLbl.numberOfLines = 2;
    [self.simpleHUDView addSubview:self.simpleNextLbl];

    self.simpleSpeedLbl = [[UILabel alloc] init];
    self.simpleSpeedLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.simpleSpeedLbl.font = [UIFont systemFontOfSize:20 weight:UIFontWeightBold];
    self.simpleSpeedLbl.textColor = [UIColor colorWithWhite:0.65 alpha:1.0];
    self.simpleSpeedLbl.textAlignment = NSTextAlignmentCenter;
    [self.simpleHUDView addSubview:self.simpleSpeedLbl];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.simpleHUDView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.simpleHUDView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.simpleHUDView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.simpleHUDView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [self.simpleArrowImg.topAnchor constraintEqualToAnchor:safe.topAnchor constant:44],
        [self.simpleArrowImg.centerXAnchor constraintEqualToAnchor:self.simpleHUDView.centerXAnchor],
        [self.simpleArrowImg.widthAnchor constraintEqualToConstant:124],
        [self.simpleArrowImg.heightAnchor constraintEqualToConstant:124],

        [self.simpleDistLbl.topAnchor constraintEqualToAnchor:self.simpleArrowImg.bottomAnchor constant:16],
        [self.simpleDistLbl.leadingAnchor constraintEqualToAnchor:self.simpleHUDView.leadingAnchor constant:20],
        [self.simpleDistLbl.trailingAnchor constraintEqualToAnchor:self.simpleHUDView.trailingAnchor constant:-20],

        [self.simpleStreetLbl.topAnchor constraintEqualToAnchor:self.simpleDistLbl.bottomAnchor constant:12],
        [self.simpleStreetLbl.leadingAnchor constraintEqualToAnchor:self.simpleHUDView.leadingAnchor constant:20],
        [self.simpleStreetLbl.trailingAnchor constraintEqualToAnchor:self.simpleHUDView.trailingAnchor constant:-20],

        [self.simpleNextLbl.topAnchor constraintEqualToAnchor:self.simpleStreetLbl.bottomAnchor constant:24],
        [self.simpleNextLbl.leadingAnchor constraintEqualToAnchor:self.simpleHUDView.leadingAnchor constant:20],
        [self.simpleNextLbl.trailingAnchor constraintEqualToAnchor:self.simpleHUDView.trailingAnchor constant:-20],

        [self.simpleSpeedLbl.topAnchor constraintEqualToAnchor:self.simpleNextLbl.bottomAnchor constant:16],
        [self.simpleSpeedLbl.centerXAnchor constraintEqualToAnchor:self.simpleHUDView.centerXAnchor]
    ]];
}

- (void)setupFloatingButtons {
    self.speedLbl = [[UILabel alloc] init];
    self.speedLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.speedLbl.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    self.speedLbl.textAlignment = NSTextAlignmentCenter;
    self.speedLbl.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
    self.speedLbl.text = @"0\nkm/h";
    self.speedLbl.numberOfLines = 2;
    self.speedLbl.layer.cornerRadius = 28;
    self.speedLbl.layer.borderWidth = 2.5;
    self.speedLbl.layer.borderColor = [self emerald].CGColor;
    self.speedLbl.layer.masksToBounds = YES;
    self.speedLbl.hidden = YES;
    [self.view addSubview:self.speedLbl];

    self.hudModeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.hudModeBtn.translatesAutoresizingMaskIntoConstraints = NO;
    self.hudModeBtn.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    self.hudModeBtn.tintColor = [self emerald];
    self.hudModeBtn.layer.cornerRadius = 22;
    [self.hudModeBtn setImage:[UIImage systemImageNamed:@"rectangle.on.rectangle"] forState:UIControlStateNormal];
    [self.hudModeBtn addTarget:self action:@selector(cycleHUDMode) forControlEvents:UIControlEventTouchUpInside];
    self.hudModeBtn.hidden = YES;
    [self.view addSubview:self.hudModeBtn];

    self.stepsBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.stepsBtn.translatesAutoresizingMaskIntoConstraints = NO;
    self.stepsBtn.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    self.stepsBtn.tintColor = [self emerald];
    self.stepsBtn.layer.cornerRadius = 22;
    [self.stepsBtn setImage:[UIImage systemImageNamed:@"list.bullet"] forState:UIControlStateNormal];
    [self.stepsBtn addTarget:self action:@selector(showUpcomingTurnsSheet) forControlEvents:UIControlEventTouchUpInside];
    self.stepsBtn.hidden = YES;
    [self.view addSubview:self.stepsBtn];

    self.voiceBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.voiceBtn.translatesAutoresizingMaskIntoConstraints = NO;
    self.voiceBtn.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    self.voiceBtn.tintColor = [self emerald];
    self.voiceBtn.layer.cornerRadius = 22;
    [self.voiceBtn setImage:[UIImage systemImageNamed:@"speaker.wave.2.fill"] forState:UIControlStateNormal];
    [self.voiceBtn addTarget:self action:@selector(toggleVoice) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.voiceBtn];

    UIButton *locBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    locBtn.translatesAutoresizingMaskIntoConstraints = NO;
    locBtn.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    locBtn.tintColor = [self emerald];
    locBtn.layer.cornerRadius = 22;
    [locBtn setImage:[UIImage systemImageNamed:@"location.fill"] forState:UIControlStateNormal];
    [locBtn addTarget:self action:@selector(recenterMap) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:locBtn];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    self.spinner.translatesAutoresizingMaskIntoConstraints = NO;
    self.spinner.color = [self emerald];
    self.spinner.hidesWhenStopped = YES;
    [self.view addSubview:self.spinner];

    self.statusToastLbl = [[UILabel alloc] init];
    self.statusToastLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusToastLbl.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.86];
    self.statusToastLbl.textColor = [UIColor whiteColor];
    self.statusToastLbl.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    self.statusToastLbl.textAlignment = NSTextAlignmentCenter;
    self.statusToastLbl.layer.cornerRadius = 16;
    self.statusToastLbl.layer.masksToBounds = YES;
    self.statusToastLbl.hidden = YES;
    [self.view addSubview:self.statusToastLbl];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [locBtn.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [locBtn.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-195],
        [locBtn.widthAnchor constraintEqualToConstant:44],
        [locBtn.heightAnchor constraintEqualToConstant:44],

        [self.voiceBtn.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [self.voiceBtn.bottomAnchor constraintEqualToAnchor:locBtn.topAnchor constant:-10],
        [self.voiceBtn.widthAnchor constraintEqualToConstant:44],
        [self.voiceBtn.heightAnchor constraintEqualToConstant:44],

        [self.stepsBtn.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [self.stepsBtn.bottomAnchor constraintEqualToAnchor:self.voiceBtn.topAnchor constant:-10],
        [self.stepsBtn.widthAnchor constraintEqualToConstant:44],
        [self.stepsBtn.heightAnchor constraintEqualToConstant:44],

        [self.hudModeBtn.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [self.hudModeBtn.bottomAnchor constraintEqualToAnchor:self.stepsBtn.topAnchor constant:-10],
        [self.hudModeBtn.widthAnchor constraintEqualToConstant:44],
        [self.hudModeBtn.heightAnchor constraintEqualToConstant:44],

        [self.speedLbl.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [self.speedLbl.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-195],
        [self.speedLbl.widthAnchor constraintEqualToConstant:56],
        [self.speedLbl.heightAnchor constraintEqualToConstant:56],

        [self.spinner.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.spinner.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],

        [self.statusToastLbl.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.statusToastLbl.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-120],
        [self.statusToastLbl.heightAnchor constraintEqualToConstant:34],
        [self.statusToastLbl.widthAnchor constraintLessThanOrEqualToConstant:320]
    ]];
}

- (void)showToast:(NSString *)msg {
    self.statusToastLbl.text = [NSString stringWithFormat:@"  %@  ", msg];
    self.statusToastLbl.hidden = NO;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if ([self.statusToastLbl.text containsString:msg]) {
            self.statusToastLbl.hidden = YES;
        }
    });
}

// ============================================================================
// Saved 1-Tap Places
// ============================================================================
- (NSArray<NSDictionary *> *)savedPlaces {
    return [[NSUserDefaults standardUserDefaults] arrayForKey:@"minavi.saved.v1"] ?: @[];
}

- (void)reloadSavedChips {
    for (UIView *sub in self.savedScroll.subviews) [sub removeFromSuperview];
    NSArray<NSDictionary *> *list = [self savedPlaces];
    CGFloat x = 0;
    for (NSInteger i = 0; i < (NSInteger)list.count; i++) {
        NSDictionary *item = list[i];
        UIButton *chip = [UIButton buttonWithType:UIButtonTypeSystem];
        [chip setTitle:[NSString stringWithFormat:@"⭐ %@", item[@"name"] ?: @"Địa điểm"] forState:UIControlStateNormal];
        [chip setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
        chip.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
        chip.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
        chip.layer.cornerRadius = 15;
        chip.tag = i;
        [chip sizeToFit];
        CGFloat w = chip.bounds.size.width + 22;
        chip.frame = CGRectMake(x, 2, w, 30);
        [chip addTarget:self action:@selector(onSavedChipTapped:) forControlEvents:UIControlEventTouchUpInside];
        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(onSavedChipLongPressed:)];
        [chip addGestureRecognizer:lp];
        [self.savedScroll addSubview:chip];
        x += w + 8;
    }
    self.savedScroll.contentSize = CGSizeMake(x, 34);
}

- (void)onSavedChipTapped:(UIButton *)sender {
    NSArray<NSDictionary *> *list = [self savedPlaces];
    if (sender.tag >= 0 && sender.tag < (NSInteger)list.count) {
        NSDictionary *d = list[sender.tag];
        CLLocationCoordinate2D c = CLLocationCoordinate2DMake([d[@"lat"] doubleValue], [d[@"lng"] doubleValue]);
        [self calculateRouteTo:c name:d[@"name"] waypoints:@[] autoStart:NO];
    }
}

- (void)onSavedChipLongPressed:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan) return;
    NSInteger idx = gr.view.tag;
    NSMutableArray *list = [[self savedPlaces] mutableCopy];
    if (idx >= 0 && idx < (NSInteger)list.count) {
        NSString *nm = list[idx][@"name"];
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Xoá địa điểm đã lưu?" message:nm preferredStyle:UIAlertControllerStyleAlert];
        [ac addAction:[UIAlertAction actionWithTitle:@"Xoá" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
            [list removeObjectAtIndex:idx];
            [[NSUserDefaults standardUserDefaults] setObject:list forKey:@"minavi.saved.v1"];
            [self reloadSavedChips];
        }]];
        [ac addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:ac animated:YES completion:nil];
    }
}

- (void)onSavePlaceTapped {
    if (!self.activeRoute) return;
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Lưu địa điểm 1 chạm"
                                                                message:@"Đặt tên dễ nhớ (VD: Nhà mình, Công ty, Chợ...)"
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = self.activeRoute.destinationName; }];
    [ac addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *nm = ac.textFields.firstObject.text;
        if (nm.length == 0) nm = self.activeRoute.destinationName;
        NSMutableArray *list = [[self savedPlaces] mutableCopy];
        [list insertObject:@{@"name": nm, @"lat": @(self.activeRoute.destinationCoord.latitude), @"lng": @(self.activeRoute.destinationCoord.longitude)} atIndex:0];
        [[NSUserDefaults standardUserDefaults] setObject:list forKey:@"minavi.saved.v1"];
        [self reloadSavedChips];
        [self showToast:[NSString stringWithFormat:@"Đã lưu '%@'", nm]];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

// ============================================================================
// Search, Paste & Waiting for Real GPS Fix on Google Maps Share
// ============================================================================
- (void)onSearchTextChanged {
    NSString *q = [self.searchField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (q.length == 0) {
        self.suggestions = @[];
        self.suggestTable.hidden = YES;
        [self.suggestTable reloadData];
    } else {
        self.completer.queryFragment = q;
    }
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    self.suggestTable.hidden = YES;
    [self handleIncomingShareText:textField.text autoStart:NO];
    return YES;
}

- (void)completerDidUpdateResults:(MKLocalSearchCompleter *)completer {
    NSInteger count = MIN(7, (NSInteger)completer.results.count);
    self.suggestions = [completer.results subarrayWithRange:NSMakeRange(0, count)];
    self.suggestTable.hidden = (self.suggestions.count == 0 || !self.searchField.isFirstResponder);
    [self.suggestTable reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.suggestions.count; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"c"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"c"];
    MKLocalSearchCompletion *item = self.suggestions[ip.row];
    cell.textLabel.text = item.title;
    cell.detailTextLabel.text = item.subtitle;
    cell.imageView.image = [UIImage systemImageNamed:@"mappin.circle.fill"];
    cell.imageView.tintColor = [self emerald];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tableView deselectRowAtIndexPath:ip animated:YES];
    MKLocalSearchCompletion *item = self.suggestions[ip.row];
    self.suggestTable.hidden = YES;
    [self.searchField resignFirstResponder];
    self.searchField.text = item.title;

    [self.spinner startAnimating];
    MKLocalSearchRequest *req = [[MKLocalSearchRequest alloc] initWithCompletion:item];
    [[[MKLocalSearch alloc] initWithRequest:req] startWithCompletionHandler:^(MKLocalSearchResponse *resp, NSError *err) {
        [self.spinner stopAnimating];
        MKMapItem *first = resp.mapItems.firstObject;
        if (first) {
            [self calculateRouteTo:first.placemark.coordinate name:(first.name ?: item.title) waypoints:@[] autoStart:NO];
        }
    }];
}

- (void)onPasteLinkTapped {
    NSString *clip = [UIPasteboard generalPasteboard].string;
    if (clip.length == 0) {
        [self showAlert:@"Bộ nhớ tạm trống" message:@"Hãy sao chép link vị trí hoặc chỉ đường từ Zalo / Google Maps trước."];
        return;
    }
    self.searchField.text = clip;
    [self handleIncomingShareText:clip autoStart:NO];
}

- (void)handleIncomingShareText:(NSString *)text autoStart:(BOOL)autoStart {
    if (text.length == 0) return;
    if (self.isNavigating) [self stopNavigation];
    [self.searchField resignFirstResponder];
    self.suggestTable.hidden = YES;

    // FIX #2: NEVER route from fake District 1 coordinates if GPS hasn't locked yet!
    if (!self.userLocation) {
        self.pendingShareText = text;
        self.pendingShareAutoStart = autoStart;
        [self.spinner startAnimating];
        [self showToast:@"Đang chốt vị trí GPS hiện tại..."];
        [self.locManager requestAlwaysAuthorization];
        [self.locManager startUpdatingLocation];
        [self.gpsWaitTimer invalidate];
        self.gpsWaitTimer = [NSTimer scheduledTimerWithTimeInterval:6.0 target:self selector:@selector(onGPSWaitTimeout) userInfo:nil repeats:NO];
        return;
    }

    [self processResolvedShareText:text autoStart:autoStart];
}

- (void)onGPSWaitTimeout {
    if (self.pendingShareText.length > 0 && !self.userLocation) {
        [self.spinner stopAnimating];
        self.pendingShareText = nil;
        [self showAlert:@"Chưa lấy được GPS hiện tại"
                message:@"Vui lòng bật Dịch vụ định vị (Location) cho MiNavi trong Cài đặt iPhone hoặc bước ra chỗ thoáng sóng GPS rồi thử lại."];
    }
}

- (void)processResolvedShareText:(NSString *)text autoStart:(BOOL)autoStart {
    [self.spinner startAnimating];
    BOOL hasLoc = (self.userLocation != nil);
    CLLocationCoordinate2D center = hasLoc ? self.userLocation.coordinate : CLLocationCoordinate2DMake(10.776889, 106.700806);

    [MNRoutingService resolveSharedText:text nearCenter:center hasCenter:hasLoc completion:^(MNResolvedShare *res, NSError *err) {
        [self.spinner stopAnimating];
        if (err || !res) {
            [self showAlert:@"Không đọc được điểm đến" message:(err.localizedDescription ?: @"Vui lòng kiểm tra lại link Google Maps.")];
            return;
        }
        if (res.modeHint != nil) {
            self.transportMode = (MNTransportMode)res.modeHint.integerValue;
            self.modeControl.selectedSegmentIndex = self.transportMode;
        }
        self.searchField.text = res.destinationName;
        BOOL shouldAuto = autoStart && [MNSettings shared].autoStartOnGoogleShare;
        [self calculateRouteTo:res.destinationCoord name:res.destinationName waypoints:res.waypoints autoStart:shouldAuto];
    }];
}

- (void)onModeChanged {
    self.transportMode = (MNTransportMode)self.modeControl.selectedSegmentIndex;
    if (self.activeRoute) {
        [self calculateRouteTo:self.activeRoute.destinationCoord name:self.activeRoute.destinationName waypoints:self.activeWaypoints autoStart:NO];
    }
}

// ============================================================================
// Route Calculation & Active Turn-by-Turn Multi-Milestone Engine
// ============================================================================
- (void)calculateRouteTo:(CLLocationCoordinate2D)dest name:(NSString *)name waypoints:(NSArray<CLLocation *> *)waypoints autoStart:(BOOL)autoStart {
    if (!self.userLocation) {
        [self showAlert:@"Đang chờ GPS" message:@"Chưa xác định được vị trí hiện tại của iPhone. Vui lòng bật quyền Vị trí."];
        return;
    }
    self.activeWaypoints = waypoints ?: @[];
    [self.spinner startAnimating];

    [MNRoutingService calculateRouteFrom:self.userLocation.coordinate
                                      to:dest
                         destinationName:name
                               waypoints:self.activeWaypoints
                               transport:self.transportMode
                              completion:^(MNCalculatedRoute *route, NSError *err) {
        [self.spinner stopAnimating];
        if (err || !route) {
            [self showAlert:@"Không tính được đường đi" message:(err.localizedDescription ?: @"Vui lòng kiểm tra kết nối mạng.")];
            return;
        }
        [self applyCalculatedRoute:route autoStart:autoStart];
    }];
}

- (void)applyCalculatedRoute:(MNCalculatedRoute *)route autoStart:(BOOL)autoStart {
    self.activeRoute = route;
    self.activeManeuverIdx = 0;
    self.lastMatchedVertex = 0;
    [self.firedMilestones removeAllObjects];

    [self.mapView removeOverlays:self.mapView.overlays];
    if (route.polyline) {
        [self.mapView addOverlay:route.polyline level:MKOverlayLevelAboveRoads];
        [self.mapView setVisibleMapRect:route.polyline.boundingMapRect
                            edgePadding:UIEdgeInsetsMake(185, 45, 230, 45)
                               animated:YES];
    }

    NSMutableArray *toRemove = [NSMutableArray array];
    for (id<MKAnnotation> ann in self.mapView.annotations) {
        if (![ann isKindOfClass:[MKUserLocation class]]) [toRemove addObject:ann];
    }
    [self.mapView removeAnnotations:toRemove];
    MKPointAnnotation *pin = [[MKPointAnnotation alloc] init];
    pin.coordinate = route.destinationCoord;
    pin.title = route.destinationName;
    [self.mapView addAnnotation:pin];

    self.previewTitleLbl.text = route.destinationName;
    self.previewMetaLbl.text = [NSString stringWithFormat:@"%@  •  %@  (%lu khúc cua)",
                                MNFormatETA(route.expectedTime),
                                MNFormatDistance(route.totalDistance),
                                (unsigned long)MAX(0, (NSInteger)route.maneuvers.count - 1)];
    NSString *wpInfo = (self.activeWaypoints.count > 0) ? [NSString stringWithFormat:@" • Bám %lu điểm Google", (unsigned long)self.activeWaypoints.count] : @"";
    self.previewEngineLbl.text = [NSString stringWithFormat:@"Nguồn: %@%@", route.engineName, wpInfo];
    self.previewCard.hidden = NO;

    if (autoStart) {
        [self startRealNavigation];
    }
}

- (void)startRealNavigation {
    if (!self.activeRoute || self.activeRoute.maneuvers.count == 0) return;
    [self.simTimer invalidate];
    self.simTimer = nil;
    self.isSimulating = NO;
    self.isNavigating = YES;
    self.activeManeuverIdx = 0;
    self.lastMatchedVertex = 0;
    self.offRouteStrikes = 0;
    [self.firedMilestones removeAllObjects];

    self.locManager.allowsBackgroundLocationUpdates = YES;
    self.locManager.pausesLocationUpdatesAutomatically = NO;
    [self.locManager startUpdatingLocation];

    self.searchPanel.hidden = YES;
    self.suggestTable.hidden = YES;
    self.previewCard.hidden = YES;
    self.navBottomBar.hidden = NO;
    self.speedLbl.hidden = NO;
    self.hudModeBtn.hidden = NO;
    self.stepsBtn.hidden = NO;
    [self applyAppearanceFromSettings];

    MNManeuver *m0 = self.activeRoute.maneuvers[0];
    MNManeuver *m1 = (self.activeRoute.maneuvers.count > 1) ? self.activeRoute.maneuvers[1] : nil;
    double d0 = m0.distanceFromStart;
    double between = m1 ? MAX(0, m1.distanceFromStart - m0.distanceFromStart) : 0;
    NSString *sum = [NSString stringWithFormat:@"Còn %@ • %@", MNFormatDistance(self.activeRoute.totalDistance), MNFormatETA(self.activeRoute.expectedTime)];

    [self refreshHUDWithManeuver:m0 nextTurn:m1 distToTurn:d0 remainDist:self.activeRoute.totalDistance remainTime:self.activeRoute.expectedTime];
    [[MNNotificationManager shared] pushManeuver:m0 nextTurn:m1 distToNextTurn:d0 distBetweenNext:between remainSummary:sum speedKmh:self.currentSpeedKmh urgent:NO force:YES];
    [[MNNotificationManager shared] speak:[NSString stringWithFormat:@"Bắt đầu dẫn đường đến %@. Còn %@ nữa, %@", self.activeRoute.destinationName, MNFormatDistance(d0), m0.instruction]];
}

- (void)startSimulation {
    if (!self.activeRoute || self.activeRoute.allCoords.count < 2) return;
    [self startRealNavigation];
    self.isSimulating = YES;
    self.locManager.allowsBackgroundLocationUpdates = NO;

    NSMutableArray<CLLocation *> *dense = [NSMutableArray array];
    NSArray<CLLocation *> *pts = self.activeRoute.allCoords;
    for (NSUInteger i = 0; i + 1 < pts.count; i++) {
        CLLocation *la = pts[i], *lb = pts[i + 1];
        double d = [la distanceFromLocation:lb];
        NSInteger segs = MAX(1, (NSInteger)ceil(d / 16.0));
        for (NSInteger s = 0; s < segs; s++) {
            double t = (double)s / (double)segs;
            double lat = la.coordinate.latitude + (lb.coordinate.latitude - la.coordinate.latitude) * t;
            double lng = la.coordinate.longitude + (lb.coordinate.longitude - la.coordinate.longitude) * t;
            [dense addObject:[[CLLocation alloc] initWithCoordinate:CLLocationCoordinate2DMake(lat, lng) altitude:5 horizontalAccuracy:5 verticalAccuracy:5 course:0 speed:10.0 timestamp:[NSDate date]]];
        }
    }
    self.simLocations = dense;
    self.simIdx = 0;
    self.simTimer = [NSTimer scheduledTimerWithTimeInterval:0.75 target:self selector:@selector(onSimTick) userInfo:nil repeats:YES];
}

- (void)onSimTick {
    if (!self.isSimulating || self.simIdx >= (NSInteger)self.simLocations.count) {
        [self.simTimer invalidate];
        self.simTimer = nil;
        return;
    }
    CLLocation *loc = self.simLocations[self.simIdx++];
    self.userLocation = loc;
    self.currentSpeedKmh = 36;
    self.speedLbl.text = @"36\nkm/h";
    [self processNavigationAtLocation:loc];
}

- (void)stopNavigation {
    [self.simTimer invalidate];
    self.simTimer = nil;
    self.isSimulating = NO;
    self.isNavigating = NO;
    self.locManager.allowsBackgroundLocationUpdates = NO;
    self.locManager.pausesLocationUpdatesAutomatically = YES;
    [[MNNotificationManager shared] stopSpeaking];
    [[MNNotificationManager shared] clearAlerts];

    self.navTopHUD.hidden = YES;
    self.simpleHUDView.hidden = YES;
    self.navBottomBar.hidden = YES;
    self.speedLbl.hidden = YES;
    self.hudModeBtn.hidden = YES;
    self.stepsBtn.hidden = YES;
    self.searchPanel.hidden = NO;
    self.previewCard.hidden = (self.activeRoute == nil);
}

- (void)clearRoute {
    [self stopNavigation];
    self.activeRoute = nil;
    self.activeWaypoints = @[];
    [self.mapView removeOverlays:self.mapView.overlays];
    NSMutableArray *toRemove = [NSMutableArray array];
    for (id<MKAnnotation> ann in self.mapView.annotations) {
        if (![ann isKindOfClass:[MKUserLocation class]]) [toRemove addObject:ann];
    }
    [self.mapView removeAnnotations:toRemove];
    self.previewCard.hidden = YES;
}

- (void)refreshHUDWithManeuver:(MNManeuver *)m nextTurn:(MNManeuver *)nxt distToTurn:(CLLocationDistance)dist remainDist:(CLLocationDistance)remDist remainTime:(NSTimeInterval)remTime {
    NSString *dStr = MNFormatDistance(dist);
    NSString *street = [MNSettings shared].shortenStreetPrefix ? MNShortenStreet(m.streetName) : m.streetName;

    // Standard Map HUD
    self.hudArrowImg.image = [UIImage systemImageNamed:m.sfSymbol];
    self.hudDistLbl.text = self.isSimulating ? [NSString stringWithFormat:@"%@ (THỬ)", dStr] : dStr;
    self.hudStreetLbl.text = [NSString stringWithFormat:@"%@ • %@", m.shortAction, street];
    self.hudNextLbl.text = nxt
        ? [NSString stringWithFormat:@"Tiếp theo: %@ %@ (%@)", nxt.bandEmoji, nxt.shortAction, MNShortenStreet(nxt.streetName)]
        : @"Sắp tới điểm đích";

    // Simple Big-Text HUD
    self.simpleArrowImg.image = [UIImage systemImageNamed:m.sfSymbol];
    self.simpleDistLbl.text = dStr;
    self.simpleStreetLbl.text = [NSString stringWithFormat:@"%@\n%@", m.shortAction.uppercaseString, street];
    self.simpleNextLbl.text = self.hudNextLbl.text;
    self.simpleSpeedLbl.text = [NSString stringWithFormat:@"Tốc độ: %ld km/h • Đang đồng bộ đồng hồ", (long)self.currentSpeedKmh];

    // Bottom Bar
    self.navEtaLbl.text = MNFormatETA(remTime);
    self.navRemainLbl.text = [NSString stringWithFormat:@"Còn %@ • %@", MNFormatDistance(remDist), self.activeRoute.engineName];
}

// ============================================================================
// Core Accurate Polyline Progress + Dynamic Multi-Milestone Alert Loop
// ============================================================================
- (void)processNavigationAtLocation:(CLLocation *)loc {
    if (!self.isNavigating || !self.activeRoute || self.activeRoute.maneuvers.count == 0) return;

    // 1. Update camera on Map 3D
    if ([MNSettings shared].phoneHUDMode != MNPhoneHUDSimpleBigText) {
        MKMapCamera *cam = [MKMapCamera cameraLookingAtCenterCoordinate:loc.coordinate
                                                           fromDistance:620
                                                                  pitch:45
                                                                heading:(loc.course >= 0 ? loc.course : self.mapView.camera.heading)];
        [self.mapView setCamera:cam animated:YES];
    }

    // 2. Project GPS accurately onto flattened road polyline
    CLLocationDistance progress = 0, offRoute = 0;
    NSInteger bestVertex = self.lastMatchedVertex;
    [self.activeRoute projectLocation:loc
                       nearVertexHint:self.lastMatchedVertex
                    outProgressMeters:&progress
                    outOffRouteMeters:&offRoute
                        outBestVertex:&bestVertex];
    self.lastMatchedVertex = bestVertex;

    // 3. Check Arrival
    CLLocation *destLoc = [[CLLocation alloc] initWithLatitude:self.activeRoute.destinationCoord.latitude longitude:self.activeRoute.destinationCoord.longitude];
    double directDestDist = [loc distanceFromLocation:destLoc];
    double remDist = MAX(0.0, self.activeRoute.totalDistance - progress);
    if (directDestDist <= 28.0 || remDist <= 22.0) {
        MNManeuver *fin = self.activeRoute.maneuvers.lastObject;
        [[MNNotificationManager shared] pushManeuver:fin nextTurn:nil distToNextTurn:0 distBetweenNext:0 remainSummary:nil speedKmh:self.currentSpeedKmh urgent:YES force:YES];
        [[MNNotificationManager shared] speak:[NSString stringWithFormat:@"Bạn đã đến nơi: %@", self.activeRoute.destinationName]];
        [self stopNavigation];
        return;
    }

    // 4. Off-Route Detection & Automatic Rerouting (real GPS only)
    if (!self.isSimulating && !self.isRerouting) {
        if (offRoute > 55.0) {
            self.offRouteStrikes++;
            if (self.offRouteStrikes >= 3 && [[NSDate date] timeIntervalSinceDate:self.lastRerouteDate] > 12.0) {
                [self triggerAutoRerouteAtLocation:loc];
                return;
            }
        } else {
            self.offRouteStrikes = 0;
        }
    }

    // 5. Find exact upcoming maneuver ahead of `progress` (ZERO off-by-one!)
    NSInteger newIdx = self.activeManeuverIdx;
    while (newIdx + 1 < (NSInteger)self.activeRoute.maneuvers.count &&
           self.activeRoute.maneuvers[newIdx].distanceFromStart <= progress + 12.0) {
        newIdx++;
    }

    BOOL justPassedTurn = (newIdx != self.activeManeuverIdx);
    self.activeManeuverIdx = newIdx;
    MNManeuver *cur = self.activeRoute.maneuvers[newIdx];
    MNManeuver *nxt = (newIdx + 1 < (NSInteger)self.activeRoute.maneuvers.count) ? self.activeRoute.maneuvers[newIdx + 1] : nil;

    double distToTurn = MAX(0.0, cur.distanceFromStart - progress);
    double distBetween = nxt ? MAX(0.0, nxt.distanceFromStart - cur.distanceFromStart) : 0;
    double spd = (loc.speed > 1.5) ? loc.speed : (self.transportMode == MNTransportMotorbike ? 8.5 : 10.5);
    NSTimeInterval remTime = remDist / MAX(4.0, spd);
    NSString *sum = [NSString stringWithFormat:@"Còn %@ • %@", MNFormatDistance(remDist), MNFormatETA(remTime)];

    [self refreshHUDWithManeuver:cur nextTurn:nxt distToTurn:distToTurn remainDist:remDist remainTime:remTime];

    MNSettings *cfg = [MNSettings shared];
    NSArray<NSNumber *> *milestonesDesc = [cfg enabledAlertDistancesDescending]; // e.g. @[300, 200, 100, 50]
    double maxMilestone = [milestonesDesc.firstObject doubleValue];
    double minMilestone = [milestonesDesc.lastObject doubleValue];

    if (justPassedTurn) {
        [self.firedMilestones removeAllObjects];
        // Optional: Reassure immediately after completing a turn if next turn is far away
        if (cfg.announceAfterTurn && distToTurn > maxMilestone + 60.0) {
            [[MNNotificationManager shared] pushManeuver:cur nextTurn:nxt distToNextTurn:distToTurn distBetweenNext:distBetween remainSummary:sum speedKmh:self.currentSpeedKmh urgent:NO force:NO];
        }
    }

    // 6. Dynamic Multi-Milestone Triggering: Pick tightest enabled milestone M where distToTurn <= M + 15m!
    NSNumber *milestoneToFire = nil;
    for (NSNumber *mNum in milestonesDesc.reverseObjectEnumerator) { // ascending: 30, 50, 100, 200, 300, 500
        double mVal = mNum.doubleValue;
        if (distToTurn <= mVal + 15.0) {
            if (![self.firedMilestones containsObject:mNum]) {
                milestoneToFire = mNum;
            }
            break; // Always pick the tightest matching milestone so short roads never double-fire!
        }
    }

    if (milestoneToFire != nil) {
        double firedVal = milestoneToFire.doubleValue;
        // Mark this milestone AND all larger milestones as fired for this maneuver
        for (NSNumber *mNum in milestonesDesc) {
            if (mNum.doubleValue >= firedVal) {
                [self.firedMilestones addObject:mNum];
            }
        }
        BOOL isUrgent = (firedVal <= MAX(50.0, minMilestone));
        [[MNNotificationManager shared] pushManeuver:cur
                                            nextTurn:nxt
                                      distToNextTurn:distToTurn
                                     distBetweenNext:distBetween
                                       remainSummary:sum
                                            speedKmh:self.currentSpeedKmh
                                              urgent:isUrgent
                                               force:isUrgent];
        NSString *spoken = isUrgent
            ? cur.instruction
            : [NSString stringWithFormat:@"Còn %@ nữa, %@", MNFormatDistance(distToTurn), cur.instruction];
        [[MNNotificationManager shared] speak:spoken];
    }
}

- (void)triggerAutoRerouteAtLocation:(CLLocation *)loc {
    self.isRerouting = YES;
    self.offRouteStrikes = 0;
    self.lastRerouteDate = [NSDate date];

    [[MNNotificationManager shared] pushRawTitle:@"🔄 Đang tìm lại đường..." body:@"Bạn vừa đi lệch lộ trình cũ" delay:0];
    [[MNNotificationManager shared] speak:@"Đang tính lại đường mới"];

    [MNRoutingService calculateRouteFrom:loc.coordinate
                                      to:self.activeRoute.destinationCoord
                         destinationName:self.activeRoute.destinationName
                               waypoints:@[]
                               transport:self.transportMode
                              completion:^(MNCalculatedRoute *newRoute, NSError *err) {
        self.isRerouting = NO;
        if (newRoute && self.isNavigating) {
            self.activeRoute = newRoute;
            self.activeManeuverIdx = 0;
            self.lastMatchedVertex = 0;
            [self.firedMilestones removeAllObjects];

            [self.mapView removeOverlays:self.mapView.overlays];
            if (newRoute.polyline) [self.mapView addOverlay:newRoute.polyline level:MKOverlayLevelAboveRoads];

            MNManeuver *m0 = newRoute.maneuvers.firstObject;
            if (m0) {
                NSString *sum = [NSString stringWithFormat:@"Còn %@ • %@", MNFormatDistance(newRoute.totalDistance), MNFormatETA(newRoute.expectedTime)];
                [[MNNotificationManager shared] pushManeuver:m0 nextTurn:nil distToNextTurn:m0.distanceFromStart distBetweenNext:0 remainSummary:sum speedKmh:self.currentSpeedKmh urgent:NO force:YES];
            }
        }
    }];
}

// ============================================================================
// CLLocationManager & MKMapView Delegates
// ============================================================================
- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations {
    CLLocation *latest = locations.lastObject;
    if (!latest || latest.horizontalAccuracy < 0 || latest.horizontalAccuracy > 80) return;
    if (self.isSimulating) return;

    BOOL firstFix = (self.userLocation == nil);
    self.userLocation = latest;
    self.completer.region = MKCoordinateRegionMakeWithDistance(latest.coordinate, 35000, 35000);

    // If a Google Maps Share link was waiting for real GPS lock, process it IMMEDIATELY now!
    if (self.pendingShareText.length > 0) {
        NSString *pText = self.pendingShareText;
        BOOL pAuto = self.pendingShareAutoStart;
        self.pendingShareText = nil;
        [self.gpsWaitTimer invalidate];
        self.gpsWaitTimer = nil;
        [self processResolvedShareText:pText autoStart:pAuto];
        return;
    }

    if (firstFix && !self.activeRoute) {
        [self.mapView setRegion:MKCoordinateRegionMakeWithDistance(latest.coordinate, 2000, 2000) animated:YES];
    }

    self.currentSpeedKmh = (latest.speed > 0.5) ? (NSInteger)round(latest.speed * 3.6) : 0;
    self.speedLbl.text = [NSString stringWithFormat:@"%ld\nkm/h", (long)self.currentSpeedKmh];

    if (self.isNavigating) {
        [self processNavigationAtLocation:latest];
    }
}

- (MKOverlayRenderer *)mapView:(MKMapView *)mapView rendererForOverlay:(id<MKOverlay>)overlay {
    if ([overlay isKindOfClass:[MKPolyline class]]) {
        MKPolylineRenderer *r = [[MKPolylineRenderer alloc] initWithPolyline:(MKPolyline *)overlay];
        r.strokeColor = [self emerald];
        r.lineWidth = 7.0;
        r.lineCap = kCGLineCapRound;
        r.lineJoin = kCGLineJoinRound;
        return r;
    }
    return [[MKOverlayRenderer alloc] initWithOverlay:overlay];
}

// ============================================================================
// Buttons, Settings Modal & Upcoming Turns List
// ============================================================================
- (void)refreshVoiceButtonIcon {
    BOOL on = [MNSettings shared].voiceEnabled;
    [self.voiceBtn setImage:[UIImage systemImageNamed:(on ? @"speaker.wave.2.fill" : @"speaker.slash.fill")] forState:UIControlStateNormal];
    self.voiceBtn.tintColor = on ? [self emerald] : [UIColor secondaryLabelColor];
}

- (void)toggleVoice {
    MNSettings *cfg = [MNSettings shared];
    cfg.voiceEnabled = !cfg.voiceEnabled;
    [self refreshVoiceButtonIcon];
    [self showToast:(cfg.voiceEnabled ? @"Đã bật giọng đọc tiếng Việt" : @"Đã tắt giọng đọc")];
}

- (void)cycleHUDMode {
    MNSettings *cfg = [MNSettings shared];
    cfg.phoneHUDMode = (MNPhoneHUDMode)((cfg.phoneHUDMode + 1) % 3);
    [self applyAppearanceFromSettings];
    [self showToast:[cfg phoneHUDTitle:cfg.phoneHUDMode]];
}

- (void)recenterMap {
    if (self.userLocation) {
        [self.mapView setRegion:MKCoordinateRegionMakeWithDistance(self.userLocation.coordinate, 1500, 1500) animated:YES];
    }
}

- (void)openFullSettings {
    MNSettingsViewController *vc = [[MNSettingsViewController alloc] init];
    __weak typeof(self) weakSelf = self;
    vc.onSettingsChanged = ^{
        [weakSelf applyAppearanceFromSettings];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)showUpcomingTurnsSheet {
    if (!self.activeRoute || self.activeRoute.maneuvers.count == 0) return;
    NSMutableString *txt = [NSMutableString string];
    NSInteger startIdx = self.isNavigating ? self.activeManeuverIdx : 0;
    double prevDist = (startIdx > 0) ? self.activeRoute.maneuvers[startIdx - 1].distanceFromStart : 0;
    for (NSInteger i = startIdx; i < (NSInteger)self.activeRoute.maneuvers.count; i++) {
        MNManeuver *m = self.activeRoute.maneuvers[i];
        double segD = MAX(0, m.distanceFromStart - prevDist);
        prevDist = m.distanceFromStart;
        [txt appendFormat:@"%ld. %@ (%@) %@\n", (long)(i - startIdx + 1), m.bandEmoji, MNFormatDistance(segD), m.instruction];
    }
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Các ngã rẽ (%@)", self.activeRoute.engineName]
                                                                message:txt
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)showAlert:(NSString *)title message:(NSString *)msg {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:msg preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

@end

// ============================================================================
// App Delegate & Entry Point
// ============================================================================
@interface MNAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) MNMainViewController *mainVC;
@end

@implementation MNAppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    [MNSettings shared];
    [MNNotificationManager shared];
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.mainVC = [[MNMainViewController alloc] init];
    self.window.rootViewController = self.mainVC;
    [self.window makeKeyAndVisible];
    return YES;
}

- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary<UIApplicationOpenURLOptionsKey,id> *)options {
    if (!url) return NO;
    if ([url.scheme.lowercaseString isEqualToString:@"minavi"]) {
        NSURLComponents *comps = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
        NSString *payload = nil;
        BOOL autoStart = YES;
        for (NSURLQueryItem *qi in comps.queryItems) {
            if ([qi.name isEqualToString:@"payload"] || [qi.name isEqualToString:@"q"]) payload = qi.value;
            if ([qi.name isEqualToString:@"autostart"]) autoStart = [qi.value isEqualToString:@"1"];
        }
        if (payload.length > 0) {
            [self.mainVC handleIncomingShareText:payload autoStart:autoStart];
            return YES;
        }
    } else {
        [self.mainVC handleIncomingShareText:url.absoluteString autoStart:YES];
        return YES;
    }
    return NO;
}

@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([MNAppDelegate class]));
    }
}
