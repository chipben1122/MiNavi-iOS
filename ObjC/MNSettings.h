#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
#import <UserNotifications/UserNotifications.h>
#import <AVFoundation/AVFoundation.h>

typedef NS_ENUM(NSInteger, MNTransportMode) {
    MNTransportMotorbike = 0,
    MNTransportCar = 1
};

typedef NS_ENUM(NSInteger, MNWatchStyle) {
    MNWatchStyleBlockWhite = 0,    // Khối Trắng Siêu To (█ ◢ ◣ ◤ ◥ - chuẩn Huawei Band)
    MNWatchStyleBlockSquare = 1,   // Khối Trắng Ô Vuông (■ ◢ ◣ ◤ ◥ - chuẩn GB2312 Mi Band)
    MNWatchStyleGiant3Line = 2,    // Mũi tên nét vẽ 3 dòng (◀━━━━)
    MNWatchStyleDoubleBold = 3,    // Mũi tên kép + chữ lớn 2 dòng
    MNWatchStyleTwoSteps = 4,      // Hiển thị luôn 2 khúc cua liên tiếp
    MNWatchStyleMinimal = 5        // Siêu tối giản (chỉ mũi tên + mét + tên đường)
};

typedef NS_ENUM(NSInteger, MNWatchWearMode) {
    MNWatchWearNormal = 0,         // Đeo bình thường (Hiển thị dọc)
    MNWatchWearLeftWrist = 1       // Đeo tay trái lái xe máy (Xoay mũi tên 90° CW)
};

typedef NS_ENUM(NSInteger, MNPowerMode) {
    MNPowerModeAlwaysOn = 0,       // Màn hình luôn bật (Kẹp giá đỡ xe máy)
    MNPowerModeBatterySaver = 1    // Tiết kiệm pin (Tắt màn hình bỏ túi, vẫn rung Band)
};

typedef NS_ENUM(NSInteger, MNMapTheme) {
    MNMapThemeLight = 0,           // Bản đồ 2D Sáng
    MNMapThemeDark = 1             // Bản đồ 2D Tối
};

typedef NS_ENUM(NSInteger, MNRoutingSource) {
    MNRoutingSourceAuto = 0,       // Tự động (Google API nếu có Key -> OSRM -> Apple)
    MNRoutingSourceOSRM = 1,       // OpenStreetMap OSRM (Miễn phí, mạnh về hẻm/xe máy)
    MNRoutingSourceApple = 2       // Apple Maps (Né Cao tốc)
};

@interface MNManeuver : NSObject
@property (nonatomic, assign) NSInteger index;
@property (nonatomic, copy) NSString *instruction;
@property (nonatomic, copy) NSString *streetName;
@property (nonatomic, copy) NSString *bandEmoji;
@property (nonatomic, copy) NSString *sfSymbol;
@property (nonatomic, copy) NSString *shortAction;
@property (nonatomic, assign) CLLocationCoordinate2D coordinate;
@property (nonatomic, assign) NSInteger vertexIndex;          // Exact vertex in flattened route polyline
@property (nonatomic, assign) CLLocationDistance distanceFromStart; // Exact meters along road from start
@property (nonatomic, assign) BOOL isArrival;
@property (nonatomic, assign) BOOL isRoundabout;
@end

@interface MNSettings : NSObject
+ (instancetype)shared;

@property (nonatomic, assign) MNWatchStyle watchStyle;
@property (nonatomic, assign) MNWatchWearMode watchWearMode;
@property (nonatomic, assign) MNPowerMode powerMode;
@property (nonatomic, assign) MNMapTheme mapTheme;
@property (nonatomic, assign) NSInteger simSpeedKmh;          // 10, 20 (default), 35, 55
@property (nonatomic, assign) MNRoutingSource routingSource;
@property (nonatomic, copy) NSString *googleAPIKey;

// Multi-select alert distances (meters)
@property (nonatomic, assign) BOOL alert500m;
@property (nonatomic, assign) BOOL alert300m;
@property (nonatomic, assign) BOOL alert200m;
@property (nonatomic, assign) BOOL alert100m;
@property (nonatomic, assign) BOOL alert50m;
@property (nonatomic, assign) BOOL alert30m;

// Card content & notification behavior
@property (nonatomic, assign) BOOL onlyNotifyBeforeTurns;     // Default YES: im lặng đường thẳng, chỉ báo khi sắp rẽ!
@property (nonatomic, assign) BOOL showStreetName;
@property (nonatomic, assign) BOOL shortenStreetPrefix;
@property (nonatomic, assign) BOOL showETA;
@property (nonatomic, assign) BOOL showNextTurnWhenClose;
@property (nonatomic, assign) BOOL announceAfterTurn;
@property (nonatomic, assign) BOOL showSpeedOnWatch;

// Cooldown, voice, automation
@property (nonatomic, assign) NSInteger cooldownSeconds; // 3, 5, or 8
@property (nonatomic, assign) BOOL voiceEnabled;
@property (nonatomic, assign) NSInteger voiceSpeedLevel; // 0=Cham, 1=Vua, 2=Nhanh
@property (nonatomic, assign) BOOL autoStartOnGoogleShare;

/// Returns sorted descending array of enabled milestone distances, e.g. @[@300, @200, @100, @50]
- (NSArray<NSNumber *> *)enabledAlertDistancesDescending;
- (NSString *)watchStyleTitle:(MNWatchStyle)style;
- (NSString *)watchWearTitle:(MNWatchWearMode)mode;
- (NSString *)powerModeTitle:(MNPowerMode)mode;
- (NSString *)mapThemeTitle:(MNMapTheme)theme;
- (NSString *)simSpeedLabel:(NSInteger)kmh;
- (NSString *)routingSourceTitle:(MNRoutingSource)src;
@end

NSString *MNFormatDistance(CLLocationDistance meters);
NSString *MNFormatETA(NSTimeInterval seconds);
NSString *MNShortenStreet(NSString *street);
NSString *MNBlockWhiteArrow(NSString *bandEmoji, BOOL useSquareBlock, BOOL rotateLeftWrist);
NSString *MNGiant3LineArrow(NSString *bandEmoji, BOOL rotateLeftWrist);
void MNParseManeuverText(NSString *instruction, BOOL isLast, NSString **outEmoji, NSString **outSymbol, NSString **outAction, BOOL *outArrive);

@interface MNNotificationManager : NSObject <UNUserNotificationCenterDelegate, AVSpeechSynthesizerDelegate>
+ (instancetype)shared;
- (void)requestPermission;
- (void)buildCardForManeuver:(MNManeuver *)maneuver
                    nextTurn:(MNManeuver *)nextTurn
              distToNextTurn:(CLLocationDistance)distToTurn
             distBetweenNext:(CLLocationDistance)distBetween
               remainSummary:(NSString *)summary
                    speedKmh:(NSInteger)speedKmh
                      urgent:(BOOL)urgent
                    outTitle:(NSString **)outTitle
                 outSubtitle:(NSString **)outSubtitle
                     outBody:(NSString **)outBody;
- (void)pushManeuver:(MNManeuver *)maneuver
            nextTurn:(MNManeuver *)nextTurn
      distToNextTurn:(CLLocationDistance)distToTurn
     distBetweenNext:(CLLocationDistance)distBetween
       remainSummary:(NSString *)summary
            speedKmh:(NSInteger)speedKmh
              urgent:(BOOL)urgent
               force:(BOOL)force;
- (void)pushRawTitle:(NSString *)title subtitle:(NSString *)subtitle body:(NSString *)body delay:(NSTimeInterval)delay;
- (void)sendLiveTestWithCurrentSettings;
- (void)clearAlerts;
- (void)speak:(NSString *)text;
- (void)stopSpeaking;
@end
