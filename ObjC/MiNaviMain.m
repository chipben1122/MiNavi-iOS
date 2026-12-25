// SEAFNavi v2.1 - Native ARM64 iOS Navigation App for iPhone + Huawei Band 11 / Xiaomi Mi Band 9
// v2.1 Upgrades:
// - Renamed to SEAFNavi (com.seaf.seafnavi, seafnavi:// + minavi://)
// - Pure 2D flat map (pitch=0, showsBuildings=NO) with 2 clean themes: Light & Dark
// - Fixed road-snapped blue vehicle puck (MNVehicleAnnotation) moving smoothly on BOTH Simulation & Real GPS
// - Removed Walking mode: clean 2-mode selector (Motorbike & Car only)
// - Adjustable Mi Band / Huawei Band simulation speed (10 / 20 / 35 / 55 km/h + Pause/Resume/Restart)
// - Giant solid white geometric block arrows (█/■ + ◢ ◣ ◤ ◥) as new default watch display

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <MapKit/MapKit.h>
#import <CoreLocation/CoreLocation.h>
#import <math.h>
#import "MNSettings.h"
#import "MNRouting.h"
#import "MNSettingsVC.h"

// ============================================================================
// Custom Road-Snapped Navigation Vehicle Puck (Blue Dot + Rotating Arrow)
// ============================================================================
@interface MNVehicleAnnotation : NSObject <MKAnnotation>
@property (nonatomic, assign) CLLocationCoordinate2D coordinate;
@property (nonatomic, assign) CLLocationDirection bearing;
@end

@implementation MNVehicleAnnotation
@end

@interface MNVehicleAnnotationView : MKAnnotationView
@property (nonatomic, strong) UIView *rotatableView;
- (void)updateBearing:(CLLocationDirection)bearing animated:(BOOL)animated;
@end

@implementation MNVehicleAnnotationView

- (instancetype)initWithAnnotation:(id<MKAnnotation>)annotation reuseIdentifier:(NSString *)reuseIdentifier {
    if ((self = [super initWithAnnotation:annotation reuseIdentifier:reuseIdentifier])) {
        self.frame = CGRectMake(0, 0, 44, 44);
        self.backgroundColor = [UIColor clearColor];
        self.canShowCallout = NO;
        self.centerOffset = CGPointZero;
        self.displayPriority = MKFeatureDisplayPriorityRequired;
        self.zPriority = MKAnnotationViewZPriorityMax;

        // Soft GPS accuracy halo
        UIView *halo = [[UIView alloc] initWithFrame:CGRectMake(4, 4, 36, 36)];
        halo.backgroundColor = [[UIColor colorWithRed:0.145 green:0.388 blue:0.922 alpha:1.0] colorWithAlphaComponent:0.22];
        halo.layer.cornerRadius = 18;
        [self addSubview:halo];

        // Rotatable arrow container
        self.rotatableView = [[UIView alloc] initWithFrame:self.bounds];
        self.rotatableView.backgroundColor = [UIColor clearColor];
        [self addSubview:self.rotatableView];

        // Forward heading chevron triangle pointing UP (0 deg = North)
        CAShapeLayer *arrow = [CAShapeLayer layer];
        UIBezierPath *tri = [UIBezierPath bezierPath];
        [tri moveToPoint:CGPointMake(22, 3)];
        [tri addLineToPoint:CGPointMake(15.5, 14)];
        [tri addLineToPoint:CGPointMake(28.5, 14)];
        [tri closePath];
        arrow.path = tri.CGPath;
        arrow.fillColor = [UIColor colorWithRed:0.145 green:0.388 blue:0.922 alpha:1.0].CGColor;
        arrow.strokeColor = [UIColor whiteColor].CGColor;
        arrow.lineWidth = 1.6;
        [self.rotatableView.layer addSublayer:arrow];

        // Solid crisp blue dot with white ring
        UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(12, 12, 20, 20)];
        dot.backgroundColor = [UIColor colorWithRed:0.145 green:0.388 blue:0.922 alpha:1.0];
        dot.layer.cornerRadius = 10;
        dot.layer.borderWidth = 3.0;
        dot.layer.borderColor = [UIColor whiteColor].CGColor;
        dot.layer.shadowColor = [UIColor blackColor].CGColor;
        dot.layer.shadowOpacity = 0.35;
        dot.layer.shadowRadius = 3;
        dot.layer.shadowOffset = CGSizeMake(0, 1);
        [self.rotatableView addSubview:dot];
    }
    return self;
}

- (void)updateBearing:(CLLocationDirection)bearing animated:(BOOL)animated {
    CGFloat rad = (CGFloat)(bearing * M_PI / 180.0);
    CGAffineTransform tf = CGAffineTransformMakeRotation(rad);
    if (animated) {
        [UIView animateWithDuration:0.18 delay:0 options:(UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState) animations:^{
            self.rotatableView.transform = tf;
        } completion:nil];
    } else {
        self.rotatableView.transform = tf;
    }
}

@end

// ============================================================================
// Main View Controller
// ============================================================================
@interface MNMainViewController : UIViewController <MKMapViewDelegate, CLLocationManagerDelegate, UITextFieldDelegate, MKLocalSearchCompleterDelegate, UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) MKMapView *mapView;
@property (nonatomic, strong) CLLocationManager *locManager;
@property (nonatomic, strong) CLLocation *userLocation;
@property (nonatomic, strong) MKLocalSearchCompleter *completer;
@property (nonatomic, strong) NSArray<MKLocalSearchCompletion *> *suggestions;

// Dedicated map annotations (separated cleanly so destination pin & vehicle puck never conflict)
@property (nonatomic, strong) MKPointAnnotation *destAnnotation;
@property (nonatomic, strong) MNVehicleAnnotation *vehicleAnnotation;

// Pending Google Share while waiting for real GPS fix
@property (nonatomic, copy) NSString *pendingShareText;
@property (nonatomic, assign) BOOL pendingShareAutoStart;
@property (nonatomic, strong) NSTimer *gpsWaitTimer;

// UI Containers
@property (nonatomic, strong) UIView *searchPanel;
@property (nonatomic, strong) UITextField *searchField;
@property (nonatomic, strong) UITableView *suggestTable;
@property (nonatomic, strong) UISegmentedControl *modeControl;
@property (nonatomic, strong) UIButton *themeQuickBtn;
@property (nonatomic, strong) UIScrollView *savedScroll;

@property (nonatomic, strong) UIView *previewCard;
@property (nonatomic, strong) UILabel *previewTitleLbl;
@property (nonatomic, strong) UILabel *previewMetaLbl;
@property (nonatomic, strong) UILabel *previewEngineLbl;

@property (nonatomic, strong) UIView *navTopHUD;
@property (nonatomic, strong) UIView *hudThenStrip;
@property (nonatomic, strong) UIImageView *hudArrowImg;
@property (nonatomic, strong) UILabel *hudDistLbl;
@property (nonatomic, strong) UILabel *hudStreetLbl;
@property (nonatomic, strong) UILabel *hudNextLbl;

// Simulation Speed Control Bar (shown only while simulating on Band!)
@property (nonatomic, strong) UIView *simControlBar;
@property (nonatomic, strong) UILabel *simSpeedTitleLbl;
@property (nonatomic, strong) NSArray<UIButton *> *simSpeedButtons;
@property (nonatomic, strong) UIButton *simPauseBtn;

@property (nonatomic, strong) UIView *navBottomBar;
@property (nonatomic, strong) UILabel *navEtaLbl;
@property (nonatomic, strong) UILabel *navRemainLbl;
@property (nonatomic, strong) UIButton *voiceBtn;
@property (nonatomic, strong) UIButton *mapThemeBtn;
@property (nonatomic, strong) UIButton *powerModeBtn;
@property (nonatomic, strong) UIButton *stepsBtn;
@property (nonatomic, strong) UILabel *powerBannerLbl;
@property (nonatomic, strong) NSLayoutConstraint *floatBottomConstraint;
@property (nonatomic, strong) NSDate *lastCameraUpdateDate;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UILabel *statusToastLbl;

// Active Route & Tracking State
@property (nonatomic, assign) MNTransportMode transportMode;
@property (nonatomic, strong) MNCalculatedRoute *activeRoute;
@property (nonatomic, strong) NSArray<CLLocation *> *activeWaypoints;
@property (nonatomic, assign) BOOL isNavigating;
@property (nonatomic, assign) BOOL isSimulating;
@property (nonatomic, assign) BOOL isSimPaused;
@property (nonatomic, assign) NSInteger activeManeuverIdx;
@property (nonatomic, assign) NSInteger lastMatchedVertex;
@property (nonatomic, strong) NSMutableSet<NSNumber *> *firedMilestones;
@property (nonatomic, assign) NSInteger offRouteStrikes;
@property (nonatomic, strong) NSDate *lastRerouteDate;
@property (nonatomic, assign) BOOL isRerouting;

// Smooth Distance-Based Band Simulator
@property (nonatomic, strong) NSTimer *simTimer;
@property (nonatomic, assign) CLLocationDistance simProgressMeters;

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
    self.lastCameraUpdateDate = [NSDate distantPast];
    self.firedMilestones = [NSMutableSet set];

    [self setupMap];
    [self setupLocationAndCompleter];
    [self setupSearchUI];
    [self setupPreviewCard];
    [self setupActiveNavUI];
    [self setupSimControlBar];
    [self setupFloatingButtons];
    [self applyAppearanceFromSettings];
    [self reloadSavedChips];

    [[MNNotificationManager shared] requestPermission];
}

- (void)applyAppearanceFromSettings {
    MNSettings *cfg = [MNSettings shared];
    BOOL isDark = (cfg.mapTheme == MNMapThemeDark);
    self.overrideUserInterfaceStyle = isDark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;

    [self.themeQuickBtn setTitle:(isDark ? @"🌙 Tối" : @"☀️ Sáng") forState:UIControlStateNormal];
    [self.mapThemeBtn setImage:[UIImage systemImageNamed:(isDark ? @"moon.fill" : @"sun.max.fill")] forState:UIControlStateNormal];
    [self applyPowerMode];
    [self refreshVoiceButtonIcon];
    [self refreshSimControlBarUI];
}

- (void)applyPowerMode {
    MNSettings *cfg = [MNSettings shared];
    BOOL saver = (cfg.powerMode == MNPowerModeBatterySaver);
    [self.powerModeBtn setImage:[UIImage systemImageNamed:(saver ? @"battery.100.bolt" : @"sun.max.circle.fill")] forState:UIControlStateNormal];
    self.powerModeBtn.tintColor = saver ? [UIColor systemOrangeColor] : [self emerald];

    if (self.isNavigating) {
        [UIApplication sharedApplication].idleTimerDisabled = !saver;
        if (saver) {
            self.locManager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters;
            self.locManager.distanceFilter = 8.0;
            self.powerBannerLbl.text = @"  🔋 Tiết kiệm pin: Tắt màn hình bỏ túi, Band vẫn rung báo rẽ  ";
            self.powerBannerLbl.hidden = NO;
        } else {
            self.locManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation;
            self.locManager.distanceFilter = 3.0;
            self.powerBannerLbl.hidden = YES;
        }
    } else {
        [UIApplication sharedApplication].idleTimerDisabled = NO;
        self.locManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation;
        self.locManager.distanceFilter = 4.0;
        self.powerBannerLbl.hidden = YES;
    }
}

- (void)setupMap {
    self.mapView = [[MKMapView alloc] initWithFrame:self.view.bounds];
    self.mapView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.mapView.delegate = self;
    self.mapView.showsUserLocation = YES;
    self.mapView.showsTraffic = YES;
    self.mapView.showsCompass = YES;
    // Pure lightweight 2D top-down map (no 3D tilt, no 3D buildings!)
    self.mapView.pitchEnabled = NO;
    self.mapView.showsBuildings = NO;
    MKCoordinateRegion vn = MKCoordinateRegionMakeWithDistance(CLLocationCoordinate2DMake(16.047079, 108.206230), 1200000, 1200000);
    [self.mapView setRegion:vn animated:NO];
    [self.view addSubview:self.mapView];
}

- (void)setupLocationAndCompleter {
    self.locManager = [[CLLocationManager alloc] init];
    self.locManager.delegate = self;
    self.locManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation;
    self.locManager.distanceFilter = 3.0;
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
    self.searchField.placeholder = @"SEAFNavi — Tìm nơi đến / dán link Google...";
    self.searchField.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightMedium];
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

    // 2 transport modes ONLY (removed Walking!)
    self.modeControl = [[UISegmentedControl alloc] initWithItems:@[@"🛵 Xe máy", @"🚗 Ô tô"]];
    self.modeControl.translatesAutoresizingMaskIntoConstraints = NO;
    self.modeControl.selectedSegmentIndex = 0;
    self.modeControl.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    [self.modeControl addTarget:self action:@selector(onModeChanged) forControlEvents:UIControlEventValueChanged];
    [self.searchPanel addSubview:self.modeControl];

    self.themeQuickBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.themeQuickBtn.translatesAutoresizingMaskIntoConstraints = NO;
    self.themeQuickBtn.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    self.themeQuickBtn.layer.cornerRadius = 10;
    [self.themeQuickBtn setTitle:@"☀️ Sáng" forState:UIControlStateNormal];
    [self.themeQuickBtn setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
    self.themeQuickBtn.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [self.themeQuickBtn addTarget:self action:@selector(toggleMapTheme) forControlEvents:UIControlEventTouchUpInside];
    [self.searchPanel addSubview:self.themeQuickBtn];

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
        [self.modeControl.trailingAnchor constraintEqualToAnchor:self.themeQuickBtn.leadingAnchor constant:-8],
        [self.modeControl.heightAnchor constraintEqualToConstant:34],

        [self.themeQuickBtn.topAnchor constraintEqualToAnchor:self.modeControl.topAnchor],
        [self.themeQuickBtn.trailingAnchor constraintEqualToAnchor:self.searchPanel.trailingAnchor],
        [self.themeQuickBtn.widthAnchor constraintEqualToConstant:88],
        [self.themeQuickBtn.heightAnchor constraintEqualToConstant:34],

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
    // Google Maps-style 2-tier emerald top navigation banner
    self.navTopHUD = [[UIView alloc] init];
    self.navTopHUD.translatesAutoresizingMaskIntoConstraints = NO;
    self.navTopHUD.backgroundColor = [UIColor colorWithRed:0.059 green:0.420 blue:0.227 alpha:1.0];
    self.navTopHUD.layer.cornerRadius = 20;
    self.navTopHUD.clipsToBounds = YES;
    self.navTopHUD.hidden = YES;
    [self.view addSubview:self.navTopHUD];

    UIView *arrowBox = [[UIView alloc] init];
    arrowBox.translatesAutoresizingMaskIntoConstraints = NO;
    arrowBox.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.18];
    arrowBox.layer.cornerRadius = 14;
    [self.navTopHUD addSubview:arrowBox];

    self.hudArrowImg = [[UIImageView alloc] init];
    self.hudArrowImg.translatesAutoresizingMaskIntoConstraints = NO;
    self.hudArrowImg.tintColor = [UIColor whiteColor];
    self.hudArrowImg.contentMode = UIViewContentModeScaleAspectFit;
    [arrowBox addSubview:self.hudArrowImg];

    self.hudDistLbl = [[UILabel alloc] init];
    self.hudDistLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.hudDistLbl.font = [UIFont systemFontOfSize:30 weight:UIFontWeightBlack];
    self.hudDistLbl.textColor = [UIColor whiteColor];
    [self.navTopHUD addSubview:self.hudDistLbl];

    self.hudStreetLbl = [[UILabel alloc] init];
    self.hudStreetLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.hudStreetLbl.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightSemibold];
    self.hudStreetLbl.textColor = [UIColor colorWithWhite:1.0 alpha:0.96];
    self.hudStreetLbl.numberOfLines = 2;
    [self.navTopHUD addSubview:self.hudStreetLbl];

    // Darker emerald "Sau đó" bottom strip (exact Google Maps 2-tier style)
    self.hudThenStrip = [[UIView alloc] init];
    self.hudThenStrip.translatesAutoresizingMaskIntoConstraints = NO;
    self.hudThenStrip.backgroundColor = [UIColor colorWithRed:0.039 green:0.310 blue:0.165 alpha:1.0];
    [self.navTopHUD addSubview:self.hudThenStrip];

    self.hudNextLbl = [[UILabel alloc] init];
    self.hudNextLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.hudNextLbl.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    self.hudNextLbl.textColor = [UIColor colorWithRed:0.86 green:0.99 blue:0.90 alpha:1.0];
    [self.hudThenStrip addSubview:self.hudNextLbl];

    self.navBottomBar = [[UIView alloc] init];
    self.navBottomBar.translatesAutoresizingMaskIntoConstraints = NO;
    self.navBottomBar.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    self.navBottomBar.layer.cornerRadius = 22;
    self.navBottomBar.layer.shadowColor = [UIColor blackColor].CGColor;
    self.navBottomBar.layer.shadowOpacity = 0.14;
    self.navBottomBar.layer.shadowRadius = 8;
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

        [arrowBox.leadingAnchor constraintEqualToAnchor:self.navTopHUD.leadingAnchor constant:14],
        [arrowBox.topAnchor constraintEqualToAnchor:self.navTopHUD.topAnchor constant:14],
        [arrowBox.widthAnchor constraintEqualToConstant:52],
        [arrowBox.heightAnchor constraintEqualToConstant:52],

        [self.hudArrowImg.centerXAnchor constraintEqualToAnchor:arrowBox.centerXAnchor],
        [self.hudArrowImg.centerYAnchor constraintEqualToAnchor:arrowBox.centerYAnchor],
        [self.hudArrowImg.widthAnchor constraintEqualToConstant:34],
        [self.hudArrowImg.heightAnchor constraintEqualToConstant:34],

        [self.hudDistLbl.topAnchor constraintEqualToAnchor:self.navTopHUD.topAnchor constant:12],
        [self.hudDistLbl.leadingAnchor constraintEqualToAnchor:arrowBox.trailingAnchor constant:12],
        [self.hudDistLbl.trailingAnchor constraintEqualToAnchor:self.navTopHUD.trailingAnchor constant:-14],

        [self.hudStreetLbl.topAnchor constraintEqualToAnchor:self.hudDistLbl.bottomAnchor constant:2],
        [self.hudStreetLbl.leadingAnchor constraintEqualToAnchor:self.hudDistLbl.leadingAnchor],
        [self.hudStreetLbl.trailingAnchor constraintEqualToAnchor:self.navTopHUD.trailingAnchor constant:-14],

        [self.hudThenStrip.topAnchor constraintEqualToAnchor:self.hudStreetLbl.bottomAnchor constant:12],
        [self.hudThenStrip.leadingAnchor constraintEqualToAnchor:self.navTopHUD.leadingAnchor],
        [self.hudThenStrip.trailingAnchor constraintEqualToAnchor:self.navTopHUD.trailingAnchor],
        [self.hudThenStrip.bottomAnchor constraintEqualToAnchor:self.navTopHUD.bottomAnchor],

        [self.hudNextLbl.topAnchor constraintEqualToAnchor:self.hudThenStrip.topAnchor constant:8],
        [self.hudNextLbl.leadingAnchor constraintEqualToAnchor:self.hudThenStrip.leadingAnchor constant:16],
        [self.hudNextLbl.trailingAnchor constraintEqualToAnchor:self.hudThenStrip.trailingAnchor constant:-16],
        [self.hudNextLbl.bottomAnchor constraintEqualToAnchor:self.hudThenStrip.bottomAnchor constant:-8],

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
// Floating Simulation Speed Bar (10 / 20 / 35 / 55 km/h + Pause + Restart)
// ============================================================================
- (void)setupSimControlBar {
    self.simControlBar = [[UIView alloc] init];
    self.simControlBar.translatesAutoresizingMaskIntoConstraints = NO;
    self.simControlBar.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    self.simControlBar.layer.cornerRadius = 18;
    self.simControlBar.layer.shadowColor = [UIColor blackColor].CGColor;
    self.simControlBar.layer.shadowOpacity = 0.14;
    self.simControlBar.layer.shadowRadius = 8;
    self.simControlBar.hidden = YES;
    [self.view addSubview:self.simControlBar];

    self.simSpeedTitleLbl = [[UILabel alloc] init];
    self.simSpeedTitleLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.simSpeedTitleLbl.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightBold];
    self.simSpeedTitleLbl.textColor = [self emerald];
    [self.simControlBar addSubview:self.simSpeedTitleLbl];

    self.simPauseBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.simPauseBtn.translatesAutoresizingMaskIntoConstraints = NO;
    self.simPauseBtn.backgroundColor = [self emerald];
    [self.simPauseBtn setTitle:@"⏸ Tạm dừng" forState:UIControlStateNormal];
    [self.simPauseBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.simPauseBtn.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightBold];
    self.simPauseBtn.layer.cornerRadius = 10;
    [self.simPauseBtn addTarget:self action:@selector(toggleSimPause) forControlEvents:UIControlEventTouchUpInside];
    [self.simControlBar addSubview:self.simPauseBtn];

    UIButton *restartBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    restartBtn.translatesAutoresizingMaskIntoConstraints = NO;
    restartBtn.backgroundColor = [[self emerald] colorWithAlphaComponent:0.14];
    [restartBtn setTitle:@"↺ Lại" forState:UIControlStateNormal];
    [restartBtn setTitleColor:[self emerald] forState:UIControlStateNormal];
    restartBtn.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightBold];
    restartBtn.layer.cornerRadius = 10;
    [restartBtn addTarget:self action:@selector(restartSimulation) forControlEvents:UIControlEventTouchUpInside];
    [self.simControlBar addSubview:restartBtn];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.distribution = UIStackViewDistributionFillEqually;
    stack.spacing = 6;
    [self.simControlBar addSubview:stack];

    NSArray<NSNumber *> *speeds = @[@10, @20, @35, @55];
    NSArray<NSString *> *speedNames = @[@"Rất chậm", @"Chậm", @"Vừa", @"Nhanh"];
    NSMutableArray<UIButton *> *btns = [NSMutableArray array];
    for (NSUInteger i = 0; i < speeds.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.tag = speeds[i].integerValue;
        b.layer.cornerRadius = 10;
        b.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightBold];
        [b setTitle:speedNames[i] forState:UIControlStateNormal];
        [b addTarget:self action:@selector(onSimSpeedTapped:) forControlEvents:UIControlEventTouchUpInside];
        [stack addArrangedSubview:b];
        [btns addObject:b];
    }
    self.simSpeedButtons = btns;

    [NSLayoutConstraint activateConstraints:@[
        [self.simControlBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [self.simControlBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12],
        [self.simControlBar.bottomAnchor constraintEqualToAnchor:self.navBottomBar.topAnchor constant:-8],

        [self.simSpeedTitleLbl.topAnchor constraintEqualToAnchor:self.simControlBar.topAnchor constant:10],
        [self.simSpeedTitleLbl.leadingAnchor constraintEqualToAnchor:self.simControlBar.leadingAnchor constant:14],
        [self.simSpeedTitleLbl.trailingAnchor constraintEqualToAnchor:self.simPauseBtn.leadingAnchor constant:-6],

        [restartBtn.centerYAnchor constraintEqualToAnchor:self.simSpeedTitleLbl.centerYAnchor],
        [restartBtn.trailingAnchor constraintEqualToAnchor:self.simControlBar.trailingAnchor constant:-12],
        [restartBtn.widthAnchor constraintEqualToConstant:52],
        [restartBtn.heightAnchor constraintEqualToConstant:28],

        [self.simPauseBtn.centerYAnchor constraintEqualToAnchor:self.simSpeedTitleLbl.centerYAnchor],
        [self.simPauseBtn.trailingAnchor constraintEqualToAnchor:restartBtn.leadingAnchor constant:-6],
        [self.simPauseBtn.widthAnchor constraintEqualToConstant:94],
        [self.simPauseBtn.heightAnchor constraintEqualToConstant:28],

        [stack.topAnchor constraintEqualToAnchor:self.simPauseBtn.bottomAnchor constant:8],
        [stack.leadingAnchor constraintEqualToAnchor:self.simControlBar.leadingAnchor constant:12],
        [stack.trailingAnchor constraintEqualToAnchor:self.simControlBar.trailingAnchor constant:-12],
        [stack.heightAnchor constraintEqualToConstant:34],
        [stack.bottomAnchor constraintEqualToAnchor:self.simControlBar.bottomAnchor constant:-10]
    ]];
}

- (void)refreshSimControlBarUI {
    MNSettings *cfg = [MNSettings shared];
    NSInteger cur = cfg.simSpeedKmh;
    self.simSpeedTitleLbl.text = [NSString stringWithFormat:@"⌚ Thử: %@", [cfg simSpeedLabel:cur]];
    [self.simPauseBtn setTitle:(self.isSimPaused ? @"▶ Tiếp tục" : @"⏸ Tạm dừng") forState:UIControlStateNormal];

    for (UIButton *b in self.simSpeedButtons) {
        BOOL active = (b.tag == cur);
        b.backgroundColor = active ? [self emerald] : [[UIColor labelColor] colorWithAlphaComponent:0.08];
        [b setTitleColor:(active ? [UIColor whiteColor] : [UIColor labelColor]) forState:UIControlStateNormal];
    }
}

- (void)onSimSpeedTapped:(UIButton *)sender {
    [MNSettings shared].simSpeedKmh = sender.tag;
    [self refreshSimControlBarUI];
    [self showToast:[NSString stringWithFormat:@"Tốc độ thử: %@", [[MNSettings shared] simSpeedLabel:sender.tag]]];
}

- (void)toggleSimPause {
    self.isSimPaused = !self.isSimPaused;
    [self refreshSimControlBarUI];
}

- (void)restartSimulation {
    if (!self.activeRoute) return;
    self.simProgressMeters = 0;
    self.activeManeuverIdx = 0;
    self.lastMatchedVertex = 0;
    [self.firedMilestones removeAllObjects];
    self.isSimPaused = NO;
    [self refreshSimControlBarUI];
    [self showToast:@"Chạy thử lại từ điểm xuất phát"];
}

- (void)setupFloatingButtons {
    self.mapThemeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.mapThemeBtn.translatesAutoresizingMaskIntoConstraints = NO;
    self.mapThemeBtn.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    self.mapThemeBtn.tintColor = [self emerald];
    self.mapThemeBtn.layer.cornerRadius = 22;
    [self.mapThemeBtn setImage:[UIImage systemImageNamed:@"sun.max.fill"] forState:UIControlStateNormal];
    [self.mapThemeBtn addTarget:self action:@selector(toggleMapTheme) forControlEvents:UIControlEventTouchUpInside];
    self.mapThemeBtn.hidden = YES;
    [self.view addSubview:self.mapThemeBtn];

    self.powerModeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.powerModeBtn.translatesAutoresizingMaskIntoConstraints = NO;
    self.powerModeBtn.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    self.powerModeBtn.tintColor = [self emerald];
    self.powerModeBtn.layer.cornerRadius = 22;
    [self.powerModeBtn setImage:[UIImage systemImageNamed:@"sun.max.circle.fill"] forState:UIControlStateNormal];
    [self.powerModeBtn addTarget:self action:@selector(togglePowerMode) forControlEvents:UIControlEventTouchUpInside];
    self.powerModeBtn.hidden = YES;
    [self.view addSubview:self.powerModeBtn];

    self.powerBannerLbl = [[UILabel alloc] init];
    self.powerBannerLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.powerBannerLbl.backgroundColor = [UIColor colorWithRed:0.12 green:0.15 blue:0.18 alpha:0.90];
    self.powerBannerLbl.textColor = [UIColor colorWithRed:0.98 green:0.80 blue:0.25 alpha:1.0];
    self.powerBannerLbl.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    self.powerBannerLbl.textAlignment = NSTextAlignmentCenter;
    self.powerBannerLbl.layer.cornerRadius = 13;
    self.powerBannerLbl.layer.masksToBounds = YES;
    self.powerBannerLbl.hidden = YES;
    [self.view addSubview:self.powerBannerLbl];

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
    self.statusToastLbl.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.88];
    self.statusToastLbl.textColor = [UIColor whiteColor];
    self.statusToastLbl.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    self.statusToastLbl.textAlignment = NSTextAlignmentCenter;
    self.statusToastLbl.layer.cornerRadius = 16;
    self.statusToastLbl.layer.masksToBounds = YES;
    self.statusToastLbl.hidden = YES;
    [self.view addSubview:self.statusToastLbl];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    self.floatBottomConstraint = [locBtn.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-195];

    [NSLayoutConstraint activateConstraints:@[
        [locBtn.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        self.floatBottomConstraint,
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

        [self.mapThemeBtn.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [self.mapThemeBtn.bottomAnchor constraintEqualToAnchor:self.stepsBtn.topAnchor constant:-10],
        [self.mapThemeBtn.widthAnchor constraintEqualToConstant:44],
        [self.mapThemeBtn.heightAnchor constraintEqualToConstant:44],

        [self.powerModeBtn.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [self.powerModeBtn.bottomAnchor constraintEqualToAnchor:self.mapThemeBtn.topAnchor constant:-10],
        [self.powerModeBtn.widthAnchor constraintEqualToConstant:44],
        [self.powerModeBtn.heightAnchor constraintEqualToConstant:44],

        [self.powerBannerLbl.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.powerBannerLbl.topAnchor constraintEqualToAnchor:self.navTopHUD.bottomAnchor constant:6],
        [self.powerBannerLbl.heightAnchor constraintEqualToConstant:26],
        [self.powerBannerLbl.widthAnchor constraintLessThanOrEqualToConstant:340],

        [self.spinner.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.spinner.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],

        [self.statusToastLbl.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.statusToastLbl.topAnchor constraintEqualToAnchor:safe.topAnchor constant:126],
        [self.statusToastLbl.heightAnchor constraintEqualToConstant:34],
        [self.statusToastLbl.widthAnchor constraintLessThanOrEqualToConstant:320]
    ]];
}

- (void)showToast:(NSString *)msg {
    self.statusToastLbl.text = [NSString stringWithFormat:@"  %@  ", msg];
    self.statusToastLbl.hidden = NO;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if ([self.statusToastLbl.text containsString:msg]) {
            self.statusToastLbl.hidden = YES;
        }
    });
}

// ============================================================================
// Vehicle Puck Management (Always Snapped & Smoothly Rotated on 2D Map!)
// ============================================================================
- (void)ensureVehiclePuckAtCoord:(CLLocationCoordinate2D)coord bearing:(CLLocationDirection)bearing animated:(BOOL)animated {
    if (!self.vehicleAnnotation) {
        self.vehicleAnnotation = [[MNVehicleAnnotation alloc] init];
        self.vehicleAnnotation.coordinate = coord;
        self.vehicleAnnotation.bearing = bearing;
        [self.mapView addAnnotation:self.vehicleAnnotation];
    } else {
        self.vehicleAnnotation.bearing = bearing;
        if (animated) {
            [UIView animateWithDuration:0.20 delay:0 options:(UIViewAnimationOptionCurveLinear | UIViewAnimationOptionBeginFromCurrentState) animations:^{
                self.vehicleAnnotation.coordinate = coord;
            } completion:nil];
        } else {
            self.vehicleAnnotation.coordinate = coord;
        }
    }
    MKAnnotationView *v = [self.mapView viewForAnnotation:self.vehicleAnnotation];
    if ([v isKindOfClass:[MNVehicleAnnotationView class]]) {
        [(MNVehicleAnnotationView *)v updateBearing:bearing animated:animated];
    }
}

- (void)removeVehiclePuck {
    if (self.vehicleAnnotation) {
        [self.mapView removeAnnotation:self.vehicleAnnotation];
        self.vehicleAnnotation = nil;
    }
}

- (void)center2DCameraOnCoord:(CLLocationCoordinate2D)coord distance:(CLLocationDistance)dist animated:(BOOL)animated {
    // Pure flat 2D camera: pitch = 0, heading = 0 (North-up lightweight & super clear!)
    MKMapCamera *cam = [MKMapCamera cameraLookingAtCenterCoordinate:coord
                                                       fromDistance:dist
                                                              pitch:0.0
                                                            heading:0.0];
    [self.mapView setCamera:cam animated:animated];
}

// ============================================================================
// Saved 1-Tap Places
// ============================================================================
- (NSArray<NSDictionary *> *)savedPlaces {
    return [[NSUserDefaults standardUserDefaults] arrayForKey:@"seafnavi.saved.v1"] ?: @[];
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
            [[NSUserDefaults standardUserDefaults] setObject:list forKey:@"seafnavi.saved.v1"];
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
        [[NSUserDefaults standardUserDefaults] setObject:list forKey:@"seafnavi.saved.v1"];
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
                message:@"Vui lòng bật Dịch vụ định vị (Location) cho SEAFNavi trong Cài đặt iPhone hoặc bước ra chỗ thoáng sóng GPS rồi thử lại."];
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
            NSInteger rawM = res.modeHint.integerValue;
            self.transportMode = (rawM == MNTransportCar) ? MNTransportCar : MNTransportMotorbike;
            self.modeControl.selectedSegmentIndex = self.transportMode;
        }
        self.searchField.text = res.destinationName;
        BOOL shouldAuto = autoStart && [MNSettings shared].autoStartOnGoogleShare;
        [self calculateRouteTo:res.destinationCoord name:res.destinationName waypoints:res.waypoints autoStart:shouldAuto];
    }];
}

- (void)onModeChanged {
    self.transportMode = (self.modeControl.selectedSegmentIndex == 1) ? MNTransportCar : MNTransportMotorbike;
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

    if (self.destAnnotation) {
        [self.mapView removeAnnotation:self.destAnnotation];
    }
    self.destAnnotation = [[MKPointAnnotation alloc] init];
    self.destAnnotation.coordinate = route.destinationCoord;
    self.destAnnotation.title = route.destinationName;
    [self.mapView addAnnotation:self.destAnnotation];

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
    self.isSimPaused = NO;
    self.isNavigating = YES;
    self.activeManeuverIdx = 0;
    self.lastMatchedVertex = 0;
    self.offRouteStrikes = 0;
    [self.firedMilestones removeAllObjects];

    self.locManager.allowsBackgroundLocationUpdates = YES;
    self.locManager.pausesLocationUpdatesAutomatically = NO;
    [self.locManager startUpdatingLocation];

    // Switch from raw system blue dot to our road-snapped directional vehicle puck!
    self.mapView.showsUserLocation = NO;
    CLLocationCoordinate2D startC = self.activeRoute.allCoords.firstObject.coordinate;
    CLLocationDirection startB = 0;
    [self.activeRoute coordinateAtDistanceMeters:0 outCoord:&startC outBearing:&startB];
    [self ensureVehiclePuckAtCoord:startC bearing:startB animated:NO];
    [self center2DCameraOnCoord:startC distance:520.0 animated:YES];

    self.searchPanel.hidden = YES;
    self.suggestTable.hidden = YES;
    self.previewCard.hidden = YES;
    self.navTopHUD.hidden = NO;
    self.navBottomBar.hidden = NO;
    self.simControlBar.hidden = YES;
    self.mapThemeBtn.hidden = NO;
    self.powerModeBtn.hidden = NO;
    self.stepsBtn.hidden = NO;
    self.floatBottomConstraint.constant = -115;
    [self.view layoutIfNeeded];
    [self applyAppearanceFromSettings];

    MNManeuver *m0 = self.activeRoute.maneuvers[0];
    MNManeuver *m1 = (self.activeRoute.maneuvers.count > 1) ? self.activeRoute.maneuvers[1] : nil;
    double d0 = m0.distanceFromStart;
    double between = m1 ? MAX(0, m1.distanceFromStart - m0.distanceFromStart) : 0;
    NSString *sum = [NSString stringWithFormat:@"Còn %@ • %@", MNFormatDistance(self.activeRoute.totalDistance), MNFormatETA(self.activeRoute.expectedTime)];

    [self refreshHUDWithManeuver:m0 nextTurn:m1 distToTurn:d0 remainDist:self.activeRoute.totalDistance remainTime:self.activeRoute.expectedTime];

    // Google Maps Start Logic: if first turn is far ahead (> maxMilestone + 40m), announce Straight Ahead distance once!
    MNSettings *cfg = [MNSettings shared];
    double maxMs = [[cfg enabledAlertDistancesDescending].firstObject doubleValue];
    if (d0 > maxMs + 40.0 && cfg.announceStraightAfterTurn) {
        [[MNNotificationManager shared] pushStraightAheadDistance:d0 nextTurn:m0 remainSummary:sum];
        [[MNNotificationManager shared] speak:[NSString stringWithFormat:@"Bắt đầu dẫn đường đến %@. Đi thẳng %@ nữa, rồi %@", self.activeRoute.destinationName, MNFormatDistance(d0), m0.instruction]];
    } else {
        [[MNNotificationManager shared] pushManeuver:m0 nextTurn:m1 distToNextTurn:d0 distBetweenNext:between remainSummary:sum urgent:NO force:YES];
        [[MNNotificationManager shared] speak:[NSString stringWithFormat:@"Bắt đầu dẫn đường đến %@. Còn %@ nữa, %@", self.activeRoute.destinationName, MNFormatDistance(d0), m0.instruction]];
    }
}

// ============================================================================
// Smooth Speed-Adjustable Band Simulation (Rất chậm / Chậm / Vừa / Nhanh + Snap!)
// ============================================================================
- (void)startSimulation {
    if (!self.activeRoute || self.activeRoute.allCoords.count < 2) return;
    [self startRealNavigation];
    self.isSimulating = YES;
    self.isSimPaused = NO;
    self.simProgressMeters = 0.0;
    self.locManager.allowsBackgroundLocationUpdates = NO;

    self.simControlBar.hidden = NO;
    self.floatBottomConstraint.constant = -215;
    [self.view layoutIfNeeded];
    [self refreshSimControlBarUI];

    // Smooth 5 Hz (0.20s) distance-based ticker — instant speed changes & road-locked puck!
    self.simTimer = [NSTimer scheduledTimerWithTimeInterval:0.20 target:self selector:@selector(onSimTick) userInfo:nil repeats:YES];
}

- (void)onSimTick {
    if (!self.isSimulating || !self.activeRoute) {
        [self.simTimer invalidate];
        self.simTimer = nil;
        return;
    }
    if (self.isSimPaused) return;

    NSInteger kmh = [MNSettings shared].simSpeedKmh;
    double mps = (double)kmh / 3.6;
    self.simProgressMeters += mps * 0.20;

    CLLocationCoordinate2D simCoord = self.activeRoute.destinationCoord;
    CLLocationDirection simBearing = 0;
    [self.activeRoute coordinateAtDistanceMeters:self.simProgressMeters outCoord:&simCoord outBearing:&simBearing];

    CLLocation *simLoc = [[CLLocation alloc] initWithCoordinate:simCoord
                                                       altitude:5.0
                                             horizontalAccuracy:3.0
                                               verticalAccuracy:3.0
                                                         course:simBearing
                                                          speed:mps
                                                      timestamp:[NSDate date]];
    [self processNavigationAtLocation:simLoc forcedBearing:simBearing hasForcedBearing:YES];
}

- (void)stopNavigation {
    [self.simTimer invalidate];
    self.simTimer = nil;
    self.isSimulating = NO;
    self.isSimPaused = NO;
    self.isNavigating = NO;
    self.locManager.allowsBackgroundLocationUpdates = NO;
    self.locManager.pausesLocationUpdatesAutomatically = YES;
    [[MNNotificationManager shared] stopSpeaking];
    [[MNNotificationManager shared] clearAlerts];

    [self removeVehiclePuck];
    self.mapView.showsUserLocation = YES;

    self.navTopHUD.hidden = YES;
    self.navBottomBar.hidden = YES;
    self.simControlBar.hidden = YES;
    self.mapThemeBtn.hidden = YES;
    self.powerModeBtn.hidden = YES;
    self.stepsBtn.hidden = YES;
    self.powerBannerLbl.hidden = YES;
    [UIApplication sharedApplication].idleTimerDisabled = NO;
    self.floatBottomConstraint.constant = -195;
    [self.view layoutIfNeeded];

    self.searchPanel.hidden = NO;
    self.previewCard.hidden = (self.activeRoute == nil);
}

- (void)clearRoute {
    [self stopNavigation];
    self.activeRoute = nil;
    self.activeWaypoints = @[];
    [self.mapView removeOverlays:self.mapView.overlays];
    if (self.destAnnotation) {
        [self.mapView removeAnnotation:self.destAnnotation];
        self.destAnnotation = nil;
    }
    self.previewCard.hidden = YES;
}

- (void)refreshHUDWithManeuver:(MNManeuver *)m nextTurn:(MNManeuver *)nxt distToTurn:(CLLocationDistance)dist remainDist:(CLLocationDistance)remDist remainTime:(NSTimeInterval)remTime {
    MNSettings *cfg = [MNSettings shared];
    double maxMs = [[cfg enabledAlertDistancesDescending].firstObject doubleValue];
    NSString *dStr = MNFormatDistance(dist);
    NSString *street = cfg.shortenStreetPrefix ? MNShortenStreet(m.streetName) : m.streetName;

    // Google Maps 2-tier visual display:
    // On a long straight stretch (> maxMs + 40m), show "Đi thẳng <dist>" on top and "Sau đó <turn>" below!
    if (!m.isArrival && dist > maxMs + 40.0) {
        self.hudArrowImg.image = [UIImage systemImageNamed:@"arrow.up"];
        self.hudDistLbl.text = self.isSimulating ? [NSString stringWithFormat:@"%@ (THỬ)", dStr] : dStr;
        self.hudStreetLbl.text = @"Đi thẳng theo tuyến đường";
        self.hudNextLbl.text = [NSString stringWithFormat:@"Sau đó  %@ %@ %@", m.bandEmoji, m.shortAction, street];
    } else {
        self.hudArrowImg.image = [UIImage systemImageNamed:m.sfSymbol];
        self.hudDistLbl.text = self.isSimulating ? [NSString stringWithFormat:@"%@ (THỬ)", dStr] : dStr;
        self.hudStreetLbl.text = [NSString stringWithFormat:@"%@ • %@", m.shortAction, street];
        if (nxt && !nxt.isArrival) {
            NSString *nStreet = cfg.shortenStreetPrefix ? MNShortenStreet(nxt.streetName) : nxt.streetName;
            self.hudNextLbl.text = [NSString stringWithFormat:@"Sau đó  %@ %@ %@", nxt.bandEmoji, nxt.shortAction, nStreet];
        } else {
            self.hudNextLbl.text = m.isArrival ? @"Bạn đã đến điểm đích" : @"Sau đó  🏁 Đến điểm đích";
        }
    }

    self.navEtaLbl.text = MNFormatETA(remTime);
    self.navRemainLbl.text = [NSString stringWithFormat:@"%@ • %@", MNFormatDistance(remDist), self.activeRoute.engineName];
}

// ============================================================================
// Core Accurate Polyline Progress + Road-Snapped 2D Puck + Multi-Milestone Loop
// ============================================================================
- (void)processNavigationAtLocation:(CLLocation *)loc forcedBearing:(CLLocationDirection)forcedBearing hasForcedBearing:(BOOL)hasForcedBearing {
    if (!self.isNavigating || !self.activeRoute || self.activeRoute.maneuvers.count == 0) return;

    // 1. Project GPS accurately onto flattened road polyline with Snap-to-Road & Bearing
    CLLocationDistance progress = 0, offRoute = 0;
    NSInteger bestVertex = self.lastMatchedVertex;
    CLLocationCoordinate2D snappedCoord = loc.coordinate;
    CLLocationDirection roadBearing = 0;
    [self.activeRoute projectLocation:loc
                       nearVertexHint:self.lastMatchedVertex
                    outProgressMeters:&progress
                    outOffRouteMeters:&offRoute
                        outBestVertex:&bestVertex
                      outSnappedCoord:&snappedCoord
                       outRoadBearing:&roadBearing];
    self.lastMatchedVertex = bestVertex;

    // 2. Road-Snapped Vehicle Marker + Smooth 2D Flat Camera Follow!
    // In simulation OR when on-road (<= 35m), snap puck 100% onto the green route line!
    BOOL snapToRoad = (self.isSimulating || offRoute <= 35.0);
    CLLocationCoordinate2D displayCoord = snapToRoad ? snappedCoord : loc.coordinate;
    CLLocationDirection displayBearing = hasForcedBearing
        ? forcedBearing
        : (snapToRoad ? roadBearing : (loc.course >= 0 ? loc.course : roadBearing));

    [self ensureVehiclePuckAtCoord:displayCoord bearing:displayBearing animated:YES];

    // In Battery Saver mode (during real navigation), throttle 2D camera redraws to every 2s to save GPU/battery
    BOOL throttleCam = (!self.isSimulating && [MNSettings shared].powerMode == MNPowerModeBatterySaver);
    if (!throttleCam || [[NSDate date] timeIntervalSinceDate:self.lastCameraUpdateDate] >= 2.0) {
        self.lastCameraUpdateDate = [NSDate date];
        [self center2DCameraOnCoord:displayCoord distance:520.0 animated:YES];
    }

    // 3. Check Arrival
    CLLocation *destLoc = [[CLLocation alloc] initWithLatitude:self.activeRoute.destinationCoord.latitude longitude:self.activeRoute.destinationCoord.longitude];
    double directDestDist = [loc distanceFromLocation:destLoc];
    double remDist = MAX(0.0, self.activeRoute.totalDistance - progress);
    if ((self.isSimulating && self.simProgressMeters >= self.activeRoute.totalDistance - 8.0) ||
        (!self.isSimulating && (directDestDist <= 28.0 || remDist <= 22.0))) {
        MNManeuver *fin = self.activeRoute.maneuvers.lastObject;
        [[MNNotificationManager shared] pushManeuver:fin nextTurn:nil distToNextTurn:0 distBetweenNext:0 remainSummary:nil urgent:YES force:YES];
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

    // 5. CRITICAL FIX: Advance to next maneuver ONLY AFTER actually passing 10m BEYOND the turn!
    // (Previous bug `<= progress + 12.0` jumped to the NEXT turn 12m BEFORE reaching the current turn!)
    NSInteger newIdx = self.activeManeuverIdx;
    while (newIdx + 1 < (NSInteger)self.activeRoute.maneuvers.count &&
           self.activeRoute.maneuvers[newIdx].distanceFromStart <= progress - 10.0) {
        newIdx++;
    }

    BOOL justPassedTurn = (newIdx != self.activeManeuverIdx);
    self.activeManeuverIdx = newIdx;
    MNManeuver *cur = self.activeRoute.maneuvers[newIdx];
    MNManeuver *nxt = (newIdx + 1 < (NSInteger)self.activeRoute.maneuvers.count) ? self.activeRoute.maneuvers[newIdx + 1] : nil;

    double distToTurn = MAX(0.0, cur.distanceFromStart - progress);
    double distBetween = nxt ? MAX(0.0, nxt.distanceFromStart - cur.distanceFromStart) : 0;
    double spd = (loc.speed > 1.5) ? loc.speed : (self.transportMode == MNTransportMotorbike ? 8.5 : 10.5);
    NSTimeInterval remTime = remDist / MAX(3.0, spd);
    NSString *sum = [NSString stringWithFormat:@"Còn %@ • %@", MNFormatDistance(remDist), MNFormatETA(remTime)];

    [self refreshHUDWithManeuver:cur nextTurn:nxt distToTurn:distToTurn remainDist:remDist remainTime:remTime];

    MNSettings *cfg = [MNSettings shared];
    NSArray<NSNumber *> *milestonesDesc = [cfg enabledAlertDistancesDescending];
    double maxMilestone = [milestonesDesc.firstObject doubleValue];
    double minMilestone = [milestonesDesc.lastObject doubleValue];

    if (justPassedTurn) {
        [self.firedMilestones removeAllObjects];
        // Google Maps Post-Turn Logic: right after finishing a turn, if the next turn is far away (> maxMilestone + 40m),
        // announce ONCE "⬆️ ĐI THẲNG <dist> • Rồi <nextTurn>", then stay 100% silent until hitting turn milestones!
        if (cfg.announceStraightAfterTurn && distToTurn > maxMilestone + 40.0) {
            [[MNNotificationManager shared] pushStraightAheadDistance:distToTurn nextTurn:cur remainSummary:sum];
            NSString *nextSpoken = cur.isArrival
                ? [NSString stringWithFormat:@"Đi thẳng %@ nữa để đến đích", MNFormatDistance(distToTurn)]
                : [NSString stringWithFormat:@"Đi thẳng %@ nữa, rồi %@", MNFormatDistance(distToTurn), cur.instruction];
            [[MNNotificationManager shared] speak:nextSpoken];
            return;
        }
    }

    // 6. Dynamic Multi-Milestone Triggering: ONLY notify when approaching an actual turn (within enabled milestones!)
    NSNumber *milestoneToFire = nil;
    for (NSNumber *mNum in milestonesDesc.reverseObjectEnumerator) {
        double mVal = mNum.doubleValue;
        if (distToTurn <= mVal + 15.0) {
            if (![self.firedMilestones containsObject:mNum]) {
                milestoneToFire = mNum;
            }
            break;
        }
    }

    if (milestoneToFire != nil) {
        double firedVal = milestoneToFire.doubleValue;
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

    [[MNNotificationManager shared] pushRawTitle:@"🔄 Đang tìm lại đường..." subtitle:nil body:@"Bạn vừa đi lệch lộ trình cũ" delay:0];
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
                double maxMs = [[[MNSettings shared] enabledAlertDistancesDescending].firstObject doubleValue];
                if (m0.distanceFromStart > maxMs + 40.0 && [MNSettings shared].announceStraightAfterTurn) {
                    [[MNNotificationManager shared] pushStraightAheadDistance:m0.distanceFromStart nextTurn:m0 remainSummary:sum];
                } else {
                    [[MNNotificationManager shared] pushManeuver:m0 nextTurn:nil distToNextTurn:m0.distanceFromStart distBetweenNext:0 remainSummary:sum urgent:NO force:YES];
                }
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
        [self center2DCameraOnCoord:latest.coordinate distance:1800.0 animated:YES];
    }

    if (self.isNavigating) {
        [self processNavigationAtLocation:latest forcedBearing:0 hasForcedBearing:NO];
    }
}

- (MKAnnotationView *)mapView:(MKMapView *)mapView viewForAnnotation:(id<MKAnnotation>)annotation {
    if ([annotation isKindOfClass:[MNVehicleAnnotation class]]) {
        static NSString *vid = @"SEAFVehiclePuck";
        MNVehicleAnnotationView *v = (MNVehicleAnnotationView *)[mapView dequeueReusableAnnotationViewWithIdentifier:vid];
        if (!v) {
            v = [[MNVehicleAnnotationView alloc] initWithAnnotation:annotation reuseIdentifier:vid];
        } else {
            v.annotation = annotation;
        }
        [v updateBearing:((MNVehicleAnnotation *)annotation).bearing animated:NO];
        return v;
    }
    return nil;
}

- (MKOverlayRenderer *)mapView:(MKMapView *)mapView rendererForOverlay:(id<MKOverlay>)overlay {
    if ([overlay isKindOfClass:[MKPolyline class]]) {
        MKPolylineRenderer *r = [[MKPolylineRenderer alloc] initWithPolyline:(MKPolyline *)overlay];
        r.strokeColor = [self emerald];
        r.lineWidth = 7.5;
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

- (void)toggleMapTheme {
    MNSettings *cfg = [MNSettings shared];
    cfg.mapTheme = (cfg.mapTheme == MNMapThemeDark) ? MNMapThemeLight : MNMapThemeDark;
    [self applyAppearanceFromSettings];
    [self showToast:[cfg mapThemeTitle:cfg.mapTheme]];
}

- (void)togglePowerMode {
    MNSettings *cfg = [MNSettings shared];
    cfg.powerMode = (cfg.powerMode == MNPowerModeBatterySaver) ? MNPowerModeAlwaysOn : MNPowerModeBatterySaver;
    [self applyPowerMode];
    [self showToast:(cfg.powerMode == MNPowerModeBatterySaver ? @"🔋 Chế độ Tiết kiệm pin" : @"🔆 Chế độ Màn hình luôn bật")];
}

- (void)recenterMap {
    if (self.isNavigating && self.vehicleAnnotation) {
        [self center2DCameraOnCoord:self.vehicleAnnotation.coordinate distance:520.0 animated:YES];
    } else if (self.userLocation) {
        [self center2DCameraOnCoord:self.userLocation.coordinate distance:1500.0 animated:YES];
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
// App Delegate & Entry Point (Supports seafnavi:// and legacy minavi://)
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
    NSString *scheme = url.scheme.lowercaseString;
    if ([scheme isEqualToString:@"seafnavi"] || [scheme isEqualToString:@"minavi"]) {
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
