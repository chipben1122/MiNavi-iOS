#import "MNSettings.h"

@implementation MNManeuver
@end

NSString *MNFormatDistance(CLLocationDistance meters) {
    if (meters < 15.0) return @"Ngay đây";
    if (meters < 1000.0) {
        NSInteger r = (NSInteger)(round(meters / 10.0) * 10.0);
        if (r < 10) r = 10;
        return [NSString stringWithFormat:@"%ld m", (long)r];
    }
    double km = meters / 1000.0;
    if (km < 10.0) return [NSString stringWithFormat:@"%.1f km", km];
    return [NSString stringWithFormat:@"%.0f km", km];
}

NSString *MNFormatETA(NSTimeInterval seconds) {
    NSInteger mins = MAX(1, (NSInteger)round(seconds / 60.0));
    if (mins < 60) return [NSString stringWithFormat:@"%ld phút", (long)mins];
    NSInteger h = mins / 60;
    NSInteger m = mins % 60;
    return m > 0 ? [NSString stringWithFormat:@"%ldg %ldp", (long)h, (long)m]
                 : [NSString stringWithFormat:@"%ld giờ", (long)h];
}

NSString *MNShortenStreet(NSString *street) {
    if (street.length == 0) return @"";
    NSArray<NSString *> *prefixes = @[@"Đường ", @"đường ", @"Phố ", @"phố "];
    for (NSString *p in prefixes) {
        if ([street hasPrefix:p]) {
            return [NSString stringWithFormat:@"Đ. %@", [street substringFromIndex:p.length]];
        }
    }
    return street;
}

// ============================================================================
// Giant Solid White Block Arrows (5x4 Geometric Matrix: █/■ + ◢ ◣ ◤ ◥ + 　)
// Inspired directly by Huawei Band / Mi Band high-contrast AMOLED display
// ============================================================================
NSString *MNBlockWhiteArrow(NSString *bandEmoji, BOOL useSquareBlock) {
    NSString *b = useSquareBlock ? @"■" : @"█";
    NSString *raw = nil;

    if ([bandEmoji isEqualToString:@"⬅️"]) {
        // Symmetric Left Turn (5x4)
        raw = @"　◢\n◢███◣\n◥█　　█\n　◥　　█";
    } else if ([bandEmoji isEqualToString:@"➡️"]) {
        // Symmetric Right Turn (5x4)
        raw = @"　　　◣\n◢███◣\n█　　█◤\n█　　◤";
    } else if ([bandEmoji isEqualToString:@"↩️"]) {
        // U-Turn (5x4, exact classic block silhouette)
        raw = @"　◢██◣\n　█　　█\n◥█◤　█\n　　　　█";
    } else if ([bandEmoji isEqualToString:@"↖️"] || [bandEmoji isEqualToString:@"↙️"]) {
        // Slight Left / Bear Left
        raw = @"██◤\n██◣\n◤◥█◣\n　　　█";
    } else if ([bandEmoji isEqualToString:@"↗️"] || [bandEmoji isEqualToString:@"↘️"]) {
        // Slight Right / Bear Right
        raw = @"　　◥██\n　　◢██\n　◢█◤◥\n　█";
    } else if ([bandEmoji isEqualToString:@"🔄"]) {
        // Roundabout with right exit arrow
        raw = @"　◢█◣\n　█　█◣\n　◥██◤\n　　█";
    } else if ([bandEmoji isEqualToString:@"🏁"]) {
        // Bold Map Pin (Arrive)
        raw = @"　◢██◣\n　█　　█\n　◥██◤\n　　◥◤";
    } else {
        // Straight Ahead (symmetric chunky up-arrow)
        raw = @"　◢◣\n◢██◣\n　██\n　██";
    }

    if (useSquareBlock) {
        return [raw stringByReplacingOccurrencesOfString:@"█" withString:b];
    }
    return raw;
}

NSString *MNGiant3LineArrow(NSString *bandEmoji) {
    if ([bandEmoji isEqualToString:@"⬅️"]) {
        return @"　 ／\n◀━━━━\n　 ＼";
    }
    if ([bandEmoji isEqualToString:@"➡️"]) {
        return @"　　 ＼\n━━━━▶\n　　 ／";
    }
    if ([bandEmoji isEqualToString:@"↖️"] || [bandEmoji isEqualToString:@"↙️"]) {
        return @"◀━━┓\n　　┃";
    }
    if ([bandEmoji isEqualToString:@"↗️"] || [bandEmoji isEqualToString:@"↘️"]) {
        return @"┏━━▶\n┃";
    }
    if ([bandEmoji isEqualToString:@"↩️"]) {
        return @"┏━━┓\n▼　┃\n　　┃";
    }
    if ([bandEmoji isEqualToString:@"🔄"]) {
        return @"┏━━▶\n◀━━┛";
    }
    if ([bandEmoji isEqualToString:@"🏁"]) {
        return @"🏁  🏁  🏁";
    }
    return @"　 ▲\n　 ┃\n　 ┃";
}

void MNParseManeuverText(NSString *instruction, BOOL isLast, NSString **outEmoji, NSString **outSymbol, NSString **outAction, BOOL *outArrive) {
    NSString *s = instruction.lowercaseString ?: @"";
    *outArrive = NO;
    if (isLast && ([s containsString:@"đích"] || [s containsString:@"đến"] || [s containsString:@"destination"] || [s containsString:@"arrive"])) {
        *outEmoji = @"🏁"; *outSymbol = @"flag.checkered"; *outAction = @"Đến nơi"; *outArrive = YES;
        return;
    }
    if ([s containsString:@"quay đầu"] || [s containsString:@"u-turn"] || [s containsString:@"uturn"]) {
        *outEmoji = @"↩️"; *outSymbol = @"arrow.uturn.down"; *outAction = @"Quay đầu"; return;
    }
    if ([s containsString:@"vòng xuyến"] || [s containsString:@"bùng binh"] || [s containsString:@"roundabout"] || [s containsString:@"rotary"]) {
        *outEmoji = @"🔄"; *outSymbol = @"arrow.triangle.2.circlepath"; *outAction = @"Vào vòng xuyến"; return;
    }
    if ([s containsString:@"ngoặt gấp sang trái"] || [s containsString:@"sharp left"]) {
        *outEmoji = @"↙️"; *outSymbol = @"arrow.down.left"; *outAction = @"Ngoặt trái"; return;
    }
    if ([s containsString:@"ngoặt gấp sang phải"] || [s containsString:@"sharp right"]) {
        *outEmoji = @"↘️"; *outSymbol = @"arrow.down.right"; *outAction = @"Ngoặt phải"; return;
    }
    if ([s containsString:@"chếch sang trái"] || [s containsString:@"chếch trái"] || [s containsString:@"nhẹ sang trái"] || [s containsString:@"slight left"] || [s containsString:@"keep left"] || [s containsString:@"phía bên trái"]) {
        *outEmoji = @"↖️"; *outSymbol = @"arrow.up.left"; *outAction = @"Chếch trái"; return;
    }
    if ([s containsString:@"chếch sang phải"] || [s containsString:@"chếch phải"] || [s containsString:@"nhẹ sang phải"] || [s containsString:@"slight right"] || [s containsString:@"keep right"] || [s containsString:@"phía bên phải"]) {
        *outEmoji = @"↗️"; *outSymbol = @"arrow.up.right"; *outAction = @"Chếch phải"; return;
    }
    if ([s containsString:@"rẽ trái"] || [s containsString:@"sang trái"] || [s containsString:@"turn left"] || [s containsString:@"left"]) {
        *outEmoji = @"⬅️"; *outSymbol = @"arrow.turn.up.left"; *outAction = @"Rẽ trái"; return;
    }
    if ([s containsString:@"rẽ phải"] || [s containsString:@"sang phải"] || [s containsString:@"turn right"] || [s containsString:@"right"]) {
        *outEmoji = @"➡️"; *outSymbol = @"arrow.turn.up.right"; *outAction = @"Rẽ phải"; return;
    }
    *outEmoji = @"⬆️"; *outSymbol = @"arrow.up"; *outAction = @"Đi thẳng";
}

// ============================================================================
// MNSettings (SEAFNavi v2.1)
// ============================================================================
@implementation MNSettings

+ (instancetype)shared {
    static MNSettings *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ inst = [[MNSettings alloc] init]; });
    return inst;
}

- (instancetype)init {
    if ((self = [super init])) {
        [[NSUserDefaults standardUserDefaults] registerDefaults:@{
            @"seaf.v21.watchStyle": @(MNWatchStyleBlockWhite),
            @"seaf.v21.mapTheme": @(MNMapThemeLight),
            @"seaf.v21.simSpeedKmh": @(20),
            @"seaf.v21.routingSource": @(MNRoutingSourceAuto),
            @"seaf.v21.googleAPIKey": @"",
            @"seaf.v21.alert500m": @(NO),
            @"seaf.v21.alert300m": @(YES),
            @"seaf.v21.alert200m": @(YES),
            @"seaf.v21.alert100m": @(YES),
            @"seaf.v21.alert50m": @(YES),
            @"seaf.v21.alert30m": @(NO),
            @"seaf.v21.showStreetName": @(YES),
            @"seaf.v21.shortenStreet": @(YES),
            @"seaf.v21.showETA": @(NO),
            @"seaf.v21.showNextTurnClose": @(YES),
            @"seaf.v21.announceAfterTurn": @(YES),
            @"seaf.v21.showSpeedOnWatch": @(NO),
            @"seaf.v21.cooldownSec": @(5),
            @"seaf.v21.voiceEnabled": @(YES),
            @"seaf.v21.voiceSpeed": @(1),
            @"seaf.v21.autoStartShare": @(YES)
        }];
    }
    return self;
}

- (NSUserDefaults *)ud { return [NSUserDefaults standardUserDefaults]; }

- (MNWatchStyle)watchStyle {
    NSInteger v = [[self ud] integerForKey:@"seaf.v21.watchStyle"];
    if (v < 0 || v > MNWatchStyleMinimal) return MNWatchStyleBlockWhite;
    return (MNWatchStyle)v;
}
- (void)setWatchStyle:(MNWatchStyle)v { [[self ud] setInteger:v forKey:@"seaf.v21.watchStyle"]; }

- (MNMapTheme)mapTheme {
    NSInteger v = [[self ud] integerForKey:@"seaf.v21.mapTheme"];
    return (v == MNMapThemeDark) ? MNMapThemeDark : MNMapThemeLight;
}
- (void)setMapTheme:(MNMapTheme)v { [[self ud] setInteger:v forKey:@"seaf.v21.mapTheme"]; }

- (NSInteger)simSpeedKmh {
    NSInteger v = [[self ud] integerForKey:@"seaf.v21.simSpeedKmh"];
    if (v != 10 && v != 20 && v != 35 && v != 55) return 20;
    return v;
}
- (void)setSimSpeedKmh:(NSInteger)v { [[self ud] setInteger:v forKey:@"seaf.v21.simSpeedKmh"]; }

- (MNRoutingSource)routingSource { return (MNRoutingSource)[[self ud] integerForKey:@"seaf.v21.routingSource"]; }
- (void)setRoutingSource:(MNRoutingSource)v { [[self ud] setInteger:v forKey:@"seaf.v21.routingSource"]; }

- (NSString *)googleAPIKey { return [[self ud] stringForKey:@"seaf.v21.googleAPIKey"] ?: @""; }
- (void)setGoogleAPIKey:(NSString *)v { [[self ud] setObject:(v ?: @"") forKey:@"seaf.v21.googleAPIKey"]; }

- (BOOL)alert500m { return [[self ud] boolForKey:@"seaf.v21.alert500m"]; }
- (void)setAlert500m:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v21.alert500m"]; }

- (BOOL)alert300m { return [[self ud] boolForKey:@"seaf.v21.alert300m"]; }
- (void)setAlert300m:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v21.alert300m"]; }

- (BOOL)alert200m { return [[self ud] boolForKey:@"seaf.v21.alert200m"]; }
- (void)setAlert200m:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v21.alert200m"]; }

- (BOOL)alert100m { return [[self ud] boolForKey:@"seaf.v21.alert100m"]; }
- (void)setAlert100m:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v21.alert100m"]; }

- (BOOL)alert50m { return [[self ud] boolForKey:@"seaf.v21.alert50m"]; }
- (void)setAlert50m:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v21.alert50m"]; }

- (BOOL)alert30m { return [[self ud] boolForKey:@"seaf.v21.alert30m"]; }
- (void)setAlert30m:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v21.alert30m"]; }

- (BOOL)showStreetName { return [[self ud] boolForKey:@"seaf.v21.showStreetName"]; }
- (void)setShowStreetName:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v21.showStreetName"]; }

- (BOOL)shortenStreetPrefix { return [[self ud] boolForKey:@"seaf.v21.shortenStreet"]; }
- (void)setShortenStreetPrefix:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v21.shortenStreet"]; }

- (BOOL)showETA { return [[self ud] boolForKey:@"seaf.v21.showETA"]; }
- (void)setShowETA:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v21.showETA"]; }

- (BOOL)showNextTurnWhenClose { return [[self ud] boolForKey:@"seaf.v21.showNextTurnClose"]; }
- (void)setShowNextTurnWhenClose:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v21.showNextTurnClose"]; }

- (BOOL)announceAfterTurn { return [[self ud] boolForKey:@"seaf.v21.announceAfterTurn"]; }
- (void)setAnnounceAfterTurn:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v21.announceAfterTurn"]; }

- (BOOL)showSpeedOnWatch { return [[self ud] boolForKey:@"seaf.v21.showSpeedOnWatch"]; }
- (void)setShowSpeedOnWatch:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v21.showSpeedOnWatch"]; }

- (NSInteger)cooldownSeconds {
    NSInteger c = [[self ud] integerForKey:@"seaf.v21.cooldownSec"];
    return (c >= 2 && c <= 20) ? c : 5;
}
- (void)setCooldownSeconds:(NSInteger)v { [[self ud] setInteger:v forKey:@"seaf.v21.cooldownSec"]; }

- (BOOL)voiceEnabled { return [[self ud] boolForKey:@"seaf.v21.voiceEnabled"]; }
- (void)setVoiceEnabled:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v21.voiceEnabled"]; }

- (NSInteger)voiceSpeedLevel { return [[self ud] integerForKey:@"seaf.v21.voiceSpeed"]; }
- (void)setVoiceSpeedLevel:(NSInteger)v { [[self ud] setInteger:v forKey:@"seaf.v21.voiceSpeed"]; }

- (BOOL)autoStartOnGoogleShare { return [[self ud] boolForKey:@"seaf.v21.autoStartShare"]; }
- (void)setAutoStartOnGoogleShare:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v21.autoStartShare"]; }

- (NSArray<NSNumber *> *)enabledAlertDistancesDescending {
    NSMutableArray<NSNumber *> *arr = [NSMutableArray array];
    if (self.alert500m) [arr addObject:@500];
    if (self.alert300m) [arr addObject:@300];
    if (self.alert200m) [arr addObject:@200];
    if (self.alert100m) [arr addObject:@100];
    if (self.alert50m)  [arr addObject:@50];
    if (self.alert30m)  [arr addObject:@30];
    if (arr.count == 0) {
        [arr addObject:@100];
        [arr addObject:@50];
    }
    return arr;
}

- (NSString *)watchStyleTitle:(MNWatchStyle)style {
    switch (style) {
        case MNWatchStyleBlockWhite:  return @"Khối Trắng Siêu To (█ Chuẩn Huawei Band)";
        case MNWatchStyleBlockSquare: return @"Khối Trắng Ô Vuông (■ Chuẩn Mi Band)";
        case MNWatchStyleGiant3Line:  return @"Nét vẽ Vector 3 dòng (◀━━━━)";
        case MNWatchStyleDoubleBold:  return @"Mũi tên kép + Chữ lớn 2 dòng";
        case MNWatchStyleTwoSteps:    return @"Hiện 2 khúc cua liên tiếp";
        case MNWatchStyleMinimal:     return @"Siêu tối giản (Gọn nhất)";
    }
}

- (NSString *)mapThemeTitle:(MNMapTheme)theme {
    return (theme == MNMapThemeDark) ? @"🌙 Bản đồ 2D Tối (Ban đêm)" : @"☀️ Bản đồ 2D Sáng (Ban ngày)";
}

- (NSString *)simSpeedLabel:(NSInteger)kmh {
    if (kmh <= 10) return @"10 km/h (Rất chậm)";
    if (kmh <= 20) return @"20 km/h (Chậm - dễ xem)";
    if (kmh <= 35) return @"35 km/h (Vừa)";
    return @"55 km/h (Nhanh)";
}

- (NSString *)routingSourceTitle:(MNRoutingSource)src {
    switch (src) {
        case MNRoutingSourceAuto:  return @"Tự động (Google API / OSRM / Apple)";
        case MNRoutingSourceOSRM:  return @"OpenStreetMap OSRM (Hẻm xe máy)";
        case MNRoutingSourceApple: return @"Apple Maps (Né Cao tốc)";
    }
}

@end

// ============================================================================
// MNNotificationManager (SEAFNavi ANCS + Vietnamese Voice)
// ============================================================================
@interface MNNotificationManager ()
@property (nonatomic, assign) NSInteger slotToggle;
@property (nonatomic, copy) NSString *lastSig;
@property (nonatomic, strong) NSDate *lastSentDate;
@property (nonatomic, strong) AVSpeechSynthesizer *synth;
@end

@implementation MNNotificationManager

+ (instancetype)shared {
    static MNNotificationManager *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ inst = [[MNNotificationManager alloc] init]; });
    return inst;
}

- (instancetype)init {
    if ((self = [super init])) {
        [UNUserNotificationCenter currentNotificationCenter].delegate = self;
        _synth = [[AVSpeechSynthesizer alloc] init];
        _synth.delegate = self;
        _lastSentDate = [NSDate distantPast];
    }
    return self;
}

- (void)requestPermission {
    [[UNUserNotificationCenter currentNotificationCenter]
        requestAuthorizationWithOptions:(UNAuthorizationOptionAlert | UNAuthorizationOptionSound | UNAuthorizationOptionBadge)
                      completionHandler:^(BOOL granted, NSError *error) {}];
}

- (void)buildCardForManeuver:(MNManeuver *)maneuver
                    nextTurn:(MNManeuver *)nextTurn
              distToNextTurn:(CLLocationDistance)distToTurn
             distBetweenNext:(CLLocationDistance)distBetween
               remainSummary:(NSString *)summary
                    speedKmh:(NSInteger)speedKmh
                      urgent:(BOOL)urgent
                    outTitle:(NSString **)outTitle
                 outSubtitle:(NSString **)outSubtitle
                     outBody:(NSString **)outBody {
    MNSettings *cfg = [MNSettings shared];
    NSString *dText = MNFormatDistance(distToTurn);
    NSString *dUpper = [dText uppercaseString];
    NSString *rawStreet = maneuver.streetName.length > 0 ? maneuver.streetName : maneuver.instruction;
    NSString *street = cfg.shortenStreetPrefix ? MNShortenStreet(rawStreet) : rawStreet;

    NSString *title = @"";
    NSString *subtitle = @"";
    NSMutableArray<NSString *> *bodyLines = [NSMutableArray array];

    if (maneuver.isArrival) {
        if (cfg.watchStyle == MNWatchStyleBlockWhite || cfg.watchStyle == MNWatchStyleBlockSquare) {
            title = @"🏁 ĐÃ ĐẾN NƠI";
            [bodyLines addObject:MNBlockWhiteArrow(@"🏁", cfg.watchStyle == MNWatchStyleBlockSquare)];
        } else {
            title = @"🏁🏁  ĐÃ ĐẾN NƠI!";
        }
        if (street.length > 0) [bodyLines addObject:street];
        *outTitle = title;
        if (outSubtitle) *outSubtitle = subtitle;
        *outBody = [bodyLines componentsJoinedByString:@"\n"];
        return;
    }

    switch (cfg.watchStyle) {
        case MNWatchStyleBlockWhite:
        case MNWatchStyleBlockSquare: {
            BOOL useSq = (cfg.watchStyle == MNWatchStyleBlockSquare);
            NSString *actUpper = maneuver.shortAction.uppercaseString;
            if ([maneuver.bandEmoji isEqualToString:@"↩️"] || [maneuver.bandEmoji isEqualToString:@"🔄"]) {
                // Clean 2-line centered header like photo 1: "↩️ QUAY ĐẦU" + subtitle "50 m"
                title = [NSString stringWithFormat:@"%@ %@", maneuver.bandEmoji, actUpper];
                subtitle = dText;
            } else {
                // Clean 1-line bold header like photo 2: "⬅️ RẼ TRÁI 200 m"
                title = [NSString stringWithFormat:@"%@ %@ %@", maneuver.bandEmoji, actUpper, dText];
            }
            [bodyLines addObject:MNBlockWhiteArrow(maneuver.bandEmoji, useSq)];
            if (cfg.showStreetName && street.length > 0) {
                [bodyLines addObject:street];
            }
            break;
        }
        case MNWatchStyleGiant3Line: {
            title = urgent
                ? [NSString stringWithFormat:@"%@%@ %@ • %@", maneuver.bandEmoji, maneuver.bandEmoji, dUpper, maneuver.shortAction.uppercaseString]
                : [NSString stringWithFormat:@"%@ %@ • %@", maneuver.bandEmoji, dUpper, maneuver.shortAction];
            [bodyLines addObject:MNGiant3LineArrow(maneuver.bandEmoji)];
            if (cfg.showStreetName && street.length > 0) {
                [bodyLines addObject:street];
            }
            break;
        }
        case MNWatchStyleDoubleBold: {
            title = [NSString stringWithFormat:@"%@%@  %@", maneuver.bandEmoji, maneuver.bandEmoji, dUpper];
            if (cfg.showStreetName && street.length > 0) {
                [bodyLines addObject:[NSString stringWithFormat:@"%@ • %@", maneuver.shortAction.uppercaseString, street]];
            } else {
                [bodyLines addObject:maneuver.shortAction.uppercaseString];
            }
            break;
        }
        case MNWatchStyleTwoSteps: {
            title = [NSString stringWithFormat:@"%@ %@ • %@", maneuver.bandEmoji, dUpper, maneuver.shortAction.uppercaseString];
            if (cfg.showStreetName && street.length > 0) [bodyLines addObject:street];
            if (nextTurn && !nextTurn.isArrival) {
                NSString *nStreet = cfg.shortenStreetPrefix ? MNShortenStreet(nextTurn.streetName) : nextTurn.streetName;
                [bodyLines addObject:[NSString stringWithFormat:@"Sau đó: %@ %@ (%@)", nextTurn.bandEmoji, nextTurn.shortAction, nStreet]];
            } else if (nextTurn && nextTurn.isArrival) {
                [bodyLines addObject:@"Sau đó: 🏁 Đến đích"];
            }
            break;
        }
        case MNWatchStyleMinimal: {
            title = [NSString stringWithFormat:@"%@ %@", maneuver.bandEmoji, dUpper];
            if (cfg.showStreetName && street.length > 0) {
                [bodyLines addObject:street];
            } else {
                [bodyLines addObject:maneuver.shortAction];
            }
            *outTitle = title;
            if (outSubtitle) *outSubtitle = subtitle;
            *outBody = [bodyLines componentsJoinedByString:@"\n"];
            return;
        }
    }

    // Optional Next Turn hint when 2 turns are close (< 150m)
    if (cfg.watchStyle != MNWatchStyleTwoSteps && cfg.showNextTurnWhenClose && nextTurn && distBetween > 0 && distBetween <= 150.0) {
        [bodyLines addObject:[NSString stringWithFormat:@"Sau đó (%@): %@ %@", MNFormatDistance(distBetween), nextTurn.bandEmoji, nextTurn.shortAction]];
    }

    // Optional ETA & Speed footer line
    NSMutableArray<NSString *> *footerParts = [NSMutableArray array];
    if (cfg.showETA && !urgent && summary.length > 0) {
        [footerParts addObject:summary];
    }
    if (cfg.showSpeedOnWatch && speedKmh > 0) {
        [footerParts addObject:[NSString stringWithFormat:@"%ld km/h", (long)speedKmh]];
    }
    if (footerParts.count > 0) {
        [bodyLines addObject:[footerParts componentsJoinedByString:@" • "]];
    }

    *outTitle = title;
    if (outSubtitle) *outSubtitle = subtitle;
    *outBody = [bodyLines componentsJoinedByString:@"\n"];
}

- (void)pushManeuver:(MNManeuver *)maneuver
            nextTurn:(MNManeuver *)nextTurn
      distToNextTurn:(CLLocationDistance)distToTurn
     distBetweenNext:(CLLocationDistance)distBetween
       remainSummary:(NSString *)summary
            speedKmh:(NSInteger)speedKmh
              urgent:(BOOL)urgent
               force:(BOOL)force {
    NSString *title = nil;
    NSString *subtitle = nil;
    NSString *body = nil;
    [self buildCardForManeuver:maneuver
                      nextTurn:nextTurn
                distToNextTurn:distToTurn
               distBetweenNext:distBetween
                 remainSummary:summary
                      speedKmh:speedKmh
                        urgent:urgent
                      outTitle:&title
                   outSubtitle:&subtitle
                       outBody:&body];

    NSTimeInterval cooldown = (NSTimeInterval)[MNSettings shared].cooldownSeconds;
    NSString *sig = [NSString stringWithFormat:@"%@|%@|%@", title, subtitle, body];
    if (!force && [[NSDate date] timeIntervalSinceDate:self.lastSentDate] < cooldown && !urgent) {
        return;
    }
    if (!force && [sig isEqualToString:self.lastSig] && [[NSDate date] timeIntervalSinceDate:self.lastSentDate] < cooldown * 2.0) {
        return;
    }
    self.lastSig = sig;
    self.lastSentDate = [NSDate date];
    [self pushRawTitle:title subtitle:subtitle body:body delay:0];
}

- (void)pushRawTitle:(NSString *)title subtitle:(NSString *)subtitle body:(NSString *)body delay:(NSTimeInterval)delay {
    NSArray<NSString *> *slots = @[@"seafnavi.turn.0", @"seafnavi.turn.1"];
    UNUserNotificationCenter *center = [UNUserNotificationCenter currentNotificationCenter];
    [center removeDeliveredNotificationsWithIdentifiers:slots];

    UNMutableNotificationContent *content = [[UNMutableNotificationContent alloc] init];
    content.title = title ?: @"SEAFNavi";
    if (subtitle.length > 0) {
        content.subtitle = subtitle;
    }
    content.body = body ?: @"";
    content.sound = [UNNotificationSound defaultSound];
    if (@available(iOS 15.0, *)) {
        content.interruptionLevel = UNNotificationInterruptionLevelTimeSensitive;
    }

    self.slotToggle = (self.slotToggle + 1) % 2;
    NSString *ident = slots[self.slotToggle];
    UNNotificationTrigger *trigger = (delay > 0.1)
        ? [UNTimeIntervalNotificationTrigger triggerWithTimeInterval:delay repeats:NO]
        : nil;
    UNNotificationRequest *req = [UNNotificationRequest requestWithIdentifier:ident content:content trigger:trigger];
    [center addNotificationRequest:req withCompletionHandler:nil];
}

- (void)sendLiveTestWithCurrentSettings {
    MNManeuver *sample = [[MNManeuver alloc] init];
    sample.bandEmoji = @"⬅️";
    sample.sfSymbol = @"arrow.turn.up.left";
    sample.shortAction = @"Rẽ trái";
    sample.streetName = @"Đường Nguyễn Huệ";
    sample.instruction = @"Rẽ trái vào Đường Nguyễn Huệ";

    MNManeuver *nxt = [[MNManeuver alloc] init];
    nxt.bandEmoji = @"➡️";
    nxt.shortAction = @"Rẽ phải";
    nxt.streetName = @"Đường Lê Lợi";

    NSString *title = nil, *subtitle = nil, *body = nil;
    [self buildCardForManeuver:sample
                      nextTurn:nxt
                distToNextTurn:200.0
               distBetweenNext:120.0
                 remainSummary:@"Còn 1.8 km • 5 phút"
                      speedKmh:35
                        urgent:NO
                      outTitle:&title
                   outSubtitle:&subtitle
                       outBody:&body];
    [self pushRawTitle:title subtitle:subtitle body:body delay:2.0];
}

- (void)clearAlerts {
    NSArray<NSString *> *slots = @[@"seafnavi.turn.0", @"seafnavi.turn.1"];
    [[UNUserNotificationCenter currentNotificationCenter] removeDeliveredNotificationsWithIdentifiers:slots];
    [[UNUserNotificationCenter currentNotificationCenter] removePendingNotificationRequestsWithIdentifiers:slots];
    self.lastSig = nil;
}

- (void)userNotificationCenter:(UNUserNotificationCenter *)center
       willPresentNotification:(UNNotification *)notification
         withCompletionHandler:(void (^)(UNNotificationPresentationOptions))completionHandler {
    completionHandler(UNNotificationPresentationOptionBanner | UNNotificationPresentationOptionList | UNNotificationPresentationOptionSound);
}

- (void)speak:(NSString *)text {
    MNSettings *cfg = [MNSettings shared];
    if (!cfg.voiceEnabled || text.length == 0) return;
    AVAudioSession *sess = [AVAudioSession sharedInstance];
    [sess setCategory:AVAudioSessionCategoryPlayback
                 mode:AVAudioSessionModeVoicePrompt
              options:(AVAudioSessionCategoryOptionDuckOthers | AVAudioSessionCategoryOptionInterruptSpokenAudioAndMixWithOthers)
                error:nil];
    [sess setActive:YES error:nil];
    if (self.synth.isSpeaking) [self.synth stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
    AVSpeechUtterance *utt = [AVSpeechUtterance speechUtteranceWithString:text];
    utt.voice = [AVSpeechSynthesisVoice voiceWithLanguage:@"vi-VN"];
    NSInteger lvl = cfg.voiceSpeedLevel;
    utt.rate = (lvl == 0) ? 0.45f : (lvl == 2 ? 0.57f : 0.51f);
    [self.synth speakUtterance:utt];
}

- (void)stopSpeaking {
    if (self.synth.isSpeaking) [self.synth stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
    [[AVAudioSession sharedInstance] setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:nil];
}

- (void)speechSynthesizer:(AVSpeechSynthesizer *)synthesizer didFinishSpeechUtterance:(AVSpeechUtterance *)utterance {
    [[AVAudioSession sharedInstance] setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:nil];
}

@end
