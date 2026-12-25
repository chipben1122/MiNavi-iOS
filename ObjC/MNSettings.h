#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
#import <UserNotifications/UserNotifications.h>
#import <AVFoundation/AVFoundation.h>

typedef NS_ENUM(NSInteger, MNTransportMode) {
    MNTransportMotorbike = 0,
    MNTransportCar = 1,
    MNTransportWalking = 2
};

typedef NS_ENUM(NSInteger, MNWatchStyle) {
    MNWatchStyleGiant3Line = 0,    // Mũi tên vector khổng lồ 3 dòng (GB2312)
    MNWatchStyleDoubleBold = 1,    // Mũi tên kép + chữ lớn 2 dòng
    MNWatchStyleTripleEmoji = 2,   // Cụm 3 mũi tên màu ⬅️⬅️⬅️
    MNWatchStyleTwoSteps = 3,      // Hiển thị luôn 2 khúc cua liên tiếp
    MNWatchStyleMinimal = 4        // Siêu tối giản (chỉ mũi tên + mét + tên đường)
};

typedef NS_ENUM(NSInteger, MNPhoneHUDMode) {
    MNPhoneHUDMapAuto = 0,         // Bản đồ 3D (Tự động Sáng/Tối)
    MNPhoneHUDMapDark = 1,         // Bản đồ 3D (Nền tối chống chói)
    MNPhoneHUDSimpleBigText = 2    // Giao diện Chữ Siêu To (Simple HUD)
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
@end

@interface MNSettings : NSObject
+ (instancetype)shared;

@property (nonatomic, assign) MNWatchStyle watchStyle;
@property (nonatomic, assign) MNPhoneHUDMode phoneHUDMode;
@property (nonatomic, assign) MNRoutingSource routingSource;
@property (nonatomic, copy) NSString *googleAPIKey;

// Multi-select alert distances (meters)
@property (nonatomic, assign) BOOL alert500m;
@property (nonatomic, assign) BOOL alert300m;
@property (nonatomic, assign) BOOL alert200m;
@property (nonatomic, assign) BOOL alert100m;
@property (nonatomic, assign) BOOL alert50m;
@property (nonatomic, assign) BOOL alert30m;

// Card content options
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
- (NSString *)phoneHUDTitle:(MNPhoneHUDMode)mode;
- (NSString *)routingSourceTitle:(MNRoutingSource)src;
@end

NSString *MNFormatDistance(CLLocationDistance meters);
NSString *MNFormatETA(NSTimeInterval seconds);
NSString *MNShortenStreet(NSString *street);
NSString *MNGiant3LineArrow(NSString *bandEmoji);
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
                     outBody:(NSString **)outBody;
- (void)pushManeuver:(MNManeuver *)maneuver
            nextTurn:(MNManeuver *)nextTurn
      distToNextTurn:(CLLocationDistance)distToTurn
     distBetweenNext:(CLLocationDistance)distBetween
       remainSummary:(NSString *)summary
            speedKmh:(NSInteger)speedKmh
              urgent:(BOOL)urgent
               force:(BOOL)force;
- (void)pushRawTitle:(NSString *)title body:(NSString *)body delay:(NSTimeInterval)delay;
- (void)sendLiveTestWithCurrentSettings;
- (void)clearAlerts;
- (void)speak:(NSString *)text;
- (void)stopSpeaking;
@end
