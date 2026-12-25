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
// Supports exact 90° Clockwise Matrix Rotation for Left-Wrist Motorbike Grip!
// ============================================================================
static NSString *MNRotateToken90CW(NSString *tok) {
    if ([tok isEqualToString:@"SE"]) return @"SW";
    if ([tok isEqualToString:@"SW"]) return @"NW";
    if ([tok isEqualToString:@"NW"]) return @"NE";
    if ([tok isEqualToString:@"NE"]) return @"SE";
    return tok;
}

static NSString *MNTokenToGlyph(NSString *tok, NSString *blockGlyph) {
    if ([tok isEqualToString:@"F"])  return blockGlyph;
    if ([tok isEqualToString:@"SE"]) return @"◢";
    if ([tok isEqualToString:@"SW"]) return @"◣";
    if ([tok isEqualToString:@"NW"]) return @"◤";
    if ([tok isEqualToString:@"NE"]) return @"◥";
    return @"　";
}

NSString *MNBlockWhiteArrow(NSString *bandEmoji, BOOL useSquareBlock, BOOL rotateLeftWrist) {
    NSArray<NSArray<NSString *> *> *grid = nil;

    if ([bandEmoji isEqualToString:@"⬅️"]) {
        grid = @[
            @[@".",  @"SE", @".",  @".",  @"."],
            @[@"SE", @"F",  @"F",  @"F",  @"SW"],
            @[@"NE", @"F",  @".",  @".",  @"F"],
            @[@".",  @"NE", @".",  @".",  @"F"]
        ];
    } else if ([bandEmoji isEqualToString:@"➡️"]) {
        grid = @[
            @[@".",  @".",  @".",  @"SW", @"."],
            @[@"SE", @"F",  @"F",  @"F",  @"SW"],
            @[@"F",  @".",  @".",  @"F",  @"NW"],
            @[@"F",  @".",  @".",  @"NW", @"."]
        ];
    } else if ([bandEmoji isEqualToString:@"↩️"]) {
        grid = @[
            @[@".",  @"SE", @"F",  @"F",  @"SW"],
            @[@".",  @"F",  @".",  @".",  @"F"],
            @[@"NE", @"F",  @"NW", @".",  @"F"],
            @[@".",  @".",  @".",  @".",  @"F"]
        ];
    } else if ([bandEmoji isEqualToString:@"↖️"] || [bandEmoji isEqualToString:@"↙️"]) {
        grid = @[
            @[@"F",  @"F",  @"NW", @".",  @"."],
            @[@"F",  @"F",  @"SW", @".",  @"."],
            @[@"NW", @"NE", @"F",  @"SW", @"."],
            @[@".",  @".",  @".",  @"F",  @"."]
        ];
    } else if ([bandEmoji isEqualToString:@"↗️"] || [bandEmoji isEqualToString:@"↘️"]) {
        grid = @[
            @[@".",  @".",  @"NE", @"F",  @"F"],
            @[@".",  @".",  @"SE", @"F",  @"F"],
            @[@".",  @"SE", @"F",  @"NW", @"NE"],
            @[@".",  @"F",  @".",  @".",  @"."]
        ];
    } else if ([bandEmoji isEqualToString:@"🔄"]) {
        grid = @[
            @[@".",  @"SE", @"F",  @"SW", @"."],
            @[@".",  @"F",  @".",  @"F",  @"SW"],
            @[@".",  @"NE", @"F",  @"F",  @"NW"],
            @[@".",  @".",  @"F",  @".",  @"."]
        ];
    } else if ([bandEmoji isEqualToString:@"🏁"]) {
        grid = @[
            @[@".",  @"SE", @"F",  @"F",  @"SW"],
            @[@".",  @"F",  @".",  @".",  @"F"],
            @[@".",  @"NE", @"F",  @"F",  @"NW"],
            @[@".",  @".",  @"NE", @"NW", @"."]
        ];
    } else {
        grid = @[
            @[@".",  @"SE", @"SW", @"."],
            @[@"SE", @"F",  @"F",  @"SW"],
            @[@".",  @"F",  @"F",  @"."],
            @[@".",  @"F",  @"F",  @"."]
        ];
    }

    if (rotateLeftWrist && ![bandEmoji isEqualToString:@"🏁"]) {
        NSInteger R = (NSInteger)grid.count;
        NSInteger C = (NSInteger)grid[0].count;
        NSMutableArray<NSArray<NSString *> *> *rot = [NSMutableArray arrayWithCapacity:C];
        for (NSInteger c = 0; c < C; c++) {
            NSMutableArray<NSString *> *row = [NSMutableArray arrayWithCapacity:R];
            for (NSInteger r = 0; r < R; r++) {
                NSString *srcTok = grid[R - 1 - r][c];
                [row addObject:MNRotateToken90CW(srcTok)];
            }
            [rot addObject:row];
        }
        grid = rot;
    }

    NSString *blockGlyph = useSquareBlock ? @"■" : @"█";
    NSMutableArray<NSString *> *lines = [NSMutableArray arrayWithCapacity:grid.count];
    for (NSArray<NSString *> *row in grid) {
        NSInteger lastNonEmpty = -1;
        for (NSInteger i = (NSInteger)row.count - 1; i >= 0; i--) {
            if (![row[i] isEqualToString:@"."]) {
                lastNonEmpty = i;
                break;
            }
        }
        if (lastNonEmpty < 0) continue;
        NSMutableString *line = [NSMutableString string];
        for (NSInteger i = 0; i <= lastNonEmpty; i++) {
            [line appendString:MNTokenToGlyph(row[i], blockGlyph)];
        }
        [lines addObject:line];
    }
    return [lines componentsJoinedByString:@"\n"];
}

NSString *MNGiant3LineArrow(NSString *bandEmoji, BOOL rotateLeftWrist) {
    if (rotateLeftWrist) {
        if ([bandEmoji isEqualToString:@"⬅️"]) return @"　 ▲\n　 ┃\n━━┛";
        if ([bandEmoji isEqualToString:@"➡️"]) return @"━━┓\n　 ┃\n　 ▼";
        if ([bandEmoji isEqualToString:@"↩️"]) return @"◀━━┓\n━━━┛";
        if ([bandEmoji isEqualToString:@"↖️"] || [bandEmoji isEqualToString:@"↙️"]) return @"　▲\n━━┛";
        if ([bandEmoji isEqualToString:@"↗️"] || [bandEmoji isEqualToString:@"↘️"]) return @"━━┓\n　▼";
        if ([bandEmoji isEqualToString:@"🔄"]) return @"┏━━┓\n┗━━▶";
        if ([bandEmoji isEqualToString:@"🏁"]) return @"🏁  🏁  🏁";
        return @"━━━━▶";
    }
    if ([bandEmoji isEqualToString:@"⬅️"]) return @"　 ／\n◀━━━━\n　 ＼";
    if ([bandEmoji isEqualToString:@"➡️"]) return @"　　 ＼\n━━━━▶\n　　 ／";
    if ([bandEmoji isEqualToString:@"↖️"] || [bandEmoji isEqualToString:@"↙️"]) return @"◀━━┓\n　　┃";
    if ([bandEmoji isEqualToString:@"↗️"] || [bandEmoji isEqualToString:@"↘️"]) return @"┏━━▶\n┃";
    if ([bandEmoji isEqualToString:@"↩️"]) return @"┏━━┓\n▼　┃\n　　┃";
    if ([bandEmoji isEqualToString:@"🔄"]) return @"┏━━▶\n◀━━┛";
    if ([bandEmoji isEqualToString:@"🏁"]) return @"🏁  🏁  🏁";
    return @"　 ▲\n　 ┃\n　 ┃";
}

void MNParseManeuverText(NSString *instruction, BOOL isLast, NSString **outEmoji, NSString **outSymbol, NSString **outAction, BOOL *outArrive) {
    NSString *s = instruction.lowercaseString ?: @"";
    *outArrive = NO;
    if (isLast && ([s containsString:@"đích"] || [s containsString:@"đến nơi"] || [s containsString:@"destination"] || [s containsString:@"arrive"])) {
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
    if ([s containsString:@"rẽ trái"] || [s containsString:@"turn left"]) {
        *outEmoji = @"⬅️"; *outSymbol = @"arrow.turn.up.left"; *outAction = @"Rẽ trái"; return;
    }
    if ([s containsString:@"rẽ phải"] || [s containsString:@"turn right"]) {
        *outEmoji = @"➡️"; *outSymbol = @"arrow.turn.up.right"; *outAction = @"Rẽ phải"; return;
    }
    if ([s containsString:@"chếch sang trái"] || [s containsString:@"chếch trái"] || [s containsString:@"nhẹ sang trái"] || [s containsString:@"slight left"] || [s containsString:@"keep left"]) {
        *outEmoji = @"↖️"; *outSymbol = @"arrow.up.left"; *outAction = @"Chếch trái"; return;
    }
    if ([s containsString:@"chếch sang phải"] || [s containsString:@"chếch phải"] || [s containsString:@"nhẹ sang phải"] || [s containsString:@"slight right"] || [s containsString:@"keep right"]) {
        *outEmoji = @"↗️"; *outSymbol = @"arrow.up.right"; *outAction = @"Chếch phải"; return;
    }
    if ([s containsString:@"sang trái"]) {
        *outEmoji = @"⬅️"; *outSymbol = @"arrow.turn.up.left"; *outAction = @"Rẽ trái"; return;
    }
    if ([s containsString:@"sang phải"]) {
        *outEmoji = @"➡️"; *outSymbol = @"arrow.turn.up.right"; *outAction = @"Rẽ phải"; return;
    }
    *outEmoji = @"⬆️"; *outSymbol = @"arrow.up"; *outAction = @"Đi thẳng";
}

// ============================================================================
// MNSettings (SEAFNavi v2.3 — Google Maps Logic & Zero km/h Clutter)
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
            @"seaf.v23.watchStyle": @(MNWatchStyleBlockWhite),
            @"seaf.v23.watchWearMode": @(MNWatchWearNormal),
            @"seaf.v23.powerMode": @(MNPowerModeAlwaysOn),
            @"seaf.v23.mapTheme": @(MNMapThemeLight),
            @"seaf.v23.simSpeedKmh": @(20),
            @"seaf.v23.routingSource": @(MNRoutingSourceAuto),
            @"seaf.v23.googleAPIKey": @"",
            @"seaf.v23.alert500m": @(NO),
            @"seaf.v23.alert300m": @(YES),
            @"seaf.v23.alert200m": @(YES),
            @"seaf.v23.alert100m": @(YES),
            @"seaf.v23.alert50m": @(YES),
            @"seaf.v23.alert30m": @(NO),
            @"seaf.v23.announceStraightAfterTurn": @(YES),
            @"seaf.v23.showStreetName": @(YES),
            @"seaf.v23.shortenStreet": @(YES),
            @"seaf.v23.showETA": @(NO),
            @"seaf.v23.showNextTurnClose": @(YES),
            @"seaf.v23.cooldownSec": @(5),
            @"seaf.v23.voiceEnabled": @(YES),
            @"seaf.v23.voiceSpeed": @(1),
            @"seaf.v23.autoStartShare": @(YES)
        }];
    }
    return self;
}

- (NSUserDefaults *)ud { return [NSUserDefaults standardUserDefaults]; }

- (MNWatchStyle)watchStyle {
    NSInteger v = [[self ud] integerForKey:@"seaf.v23.watchStyle"];
    if (v < 0 || v > MNWatchStyleMinimal) return MNWatchStyleBlockWhite;
    return (MNWatchStyle)v;
}
- (void)setWatchStyle:(MNWatchStyle)v { [[self ud] setInteger:v forKey:@"seaf.v23.watchStyle"]; }

- (MNWatchWearMode)watchWearMode {
    return ([[self ud] integerForKey:@"seaf.v23.watchWearMode"] == MNWatchWearLeftWrist) ? MNWatchWearLeftWrist : MNWatchWearNormal;
}
- (void)setWatchWearMode:(MNWatchWearMode)v { [[self ud] setInteger:v forKey:@"seaf.v23.watchWearMode"]; }

- (MNPowerMode)powerMode {
    return ([[self ud] integerForKey:@"seaf.v23.powerMode"] == MNPowerModeBatterySaver) ? MNPowerModeBatterySaver : MNPowerModeAlwaysOn;
}
- (void)setPowerMode:(MNPowerMode)v { [[self ud] setInteger:v forKey:@"seaf.v23.powerMode"]; }

- (MNMapTheme)mapTheme {
    return ([[self ud] integerForKey:@"seaf.v23.mapTheme"] == MNMapThemeDark) ? MNMapThemeDark : MNMapThemeLight;
}
- (void)setMapTheme:(MNMapTheme)v { [[self ud] setInteger:v forKey:@"seaf.v23.mapTheme"]; }

- (NSInteger)simSpeedKmh {
    NSInteger v = [[self ud] integerForKey:@"seaf.v23.simSpeedKmh"];
    if (v != 10 && v != 20 && v != 35 && v != 55) return 20;
    return v;
}
- (void)setSimSpeedKmh:(NSInteger)v { [[self ud] setInteger:v forKey:@"seaf.v23.simSpeedKmh"]; }

- (MNRoutingSource)routingSource { return (MNRoutingSource)[[self ud] integerForKey:@"seaf.v23.routingSource"]; }
- (void)setRoutingSource:(MNRoutingSource)v { [[self ud] setInteger:v forKey:@"seaf.v23.routingSource"]; }

- (NSString *)googleAPIKey { return [[self ud] stringForKey:@"seaf.v23.googleAPIKey"] ?: @""; }
- (void)setGoogleAPIKey:(NSString *)v { [[self ud] setObject:(v ?: @"") forKey:@"seaf.v23.googleAPIKey"]; }

- (BOOL)alert500m { return [[self ud] boolForKey:@"seaf.v23.alert500m"]; }
- (void)setAlert500m:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v23.alert500m"]; }

- (BOOL)alert300m { return [[self ud] boolForKey:@"seaf.v23.alert300m"]; }
- (void)setAlert300m:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v23.alert300m"]; }

- (BOOL)alert200m { return [[self ud] boolForKey:@"seaf.v23.alert200m"]; }
- (void)setAlert200m:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v23.alert200m"]; }

- (BOOL)alert100m { return [[self ud] boolForKey:@"seaf.v23.alert100m"]; }
- (void)setAlert100m:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v23.alert100m"]; }

- (BOOL)alert50m { return [[self ud] boolForKey:@"seaf.v23.alert50m"]; }
- (void)setAlert50m:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v23.alert50m"]; }

- (BOOL)alert30m { return [[self ud] boolForKey:@"seaf.v23.alert30m"]; }
- (void)setAlert30m:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v23.alert30m"]; }

- (BOOL)announceStraightAfterTurn { return [[self ud] boolForKey:@"seaf.v23.announceStraightAfterTurn"]; }
- (void)setAnnounceStraightAfterTurn:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v23.announceStraightAfterTurn"]; }

- (BOOL)showStreetName { return [[self ud] boolForKey:@"seaf.v23.showStreetName"]; }
- (void)setShowStreetName:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v23.showStreetName"]; }

- (BOOL)shortenStreetPrefix { return [[self ud] boolForKey:@"seaf.v23.shortenStreet"]; }
- (void)setShortenStreetPrefix:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v23.shortenStreet"]; }

- (BOOL)showETA { return [[self ud] boolForKey:@"seaf.v23.showETA"]; }
- (void)setShowETA:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v23.showETA"]; }

- (BOOL)showNextTurnWhenClose { return [[self ud] boolForKey:@"seaf.v23.showNextTurnClose"]; }
- (void)setShowNextTurnWhenClose:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v23.showNextTurnClose"]; }

- (NSInteger)cooldownSeconds {
    NSInteger c = [[self ud] integerForKey:@"seaf.v23.cooldownSec"];
    return (c >= 2 && c <= 20) ? c : 5;
}
- (void)setCooldownSeconds:(NSInteger)v { [[self ud] setInteger:v forKey:@"seaf.v23.cooldownSec"]; }

- (BOOL)voiceEnabled { return [[self ud] boolForKey:@"seaf.v23.voiceEnabled"]; }
- (void)setVoiceEnabled:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v23.voiceEnabled"]; }

- (NSInteger)voiceSpeedLevel { return [[self ud] integerForKey:@"seaf.v23.voiceSpeed"]; }
- (void)setVoiceSpeedLevel:(NSInteger)v { [[self ud] setInteger:v forKey:@"seaf.v23.voiceSpeed"]; }

- (BOOL)autoStartOnGoogleShare { return [[self ud] boolForKey:@"seaf.v23.autoStartShare"]; }
- (void)setAutoStartOnGoogleShare:(BOOL)v { [[self ud] setBool:v forKey:@"seaf.v23.autoStartShare"]; }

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

- (NSString *)watchWearTitle:(MNWatchWearMode)mode {
    return (mode == MNWatchWearLeftWrist)
        ? @"🏍️ Đeo tay trái lái xe (Xoay mũi tên 90°)"
        : @"✋ Đeo bình thường (Hiển thị dọc)";
}

- (NSString *)powerModeTitle:(MNPowerMode)mode {
    return (mode == MNPowerModeBatterySaver)
        ? @"🔋 Tiết kiệm pin (Khoá màn bỏ túi, vẫn rung Band)"
        : @"🔆 Màn hình luôn bật (Kẹp giá đỡ xe máy)";
}

- (NSString *)mapThemeTitle:(MNMapTheme)theme {
    return (theme == MNMapThemeDark) ? @"🌙 Bản đồ 2D Tối (Ban đêm)" : @"☀️ Bản đồ 2D Sáng (Ban ngày)";
}

- (NSString *)simSpeedLabel:(NSInteger)kmh {
    if (kmh <= 10) return @"Rất chậm";
    if (kmh <= 20) return @"Chậm (dễ xem)";
    if (kmh <= 35) return @"Vừa";
    return @"Nhanh";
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
// MNNotificationManager (SEAFNavi v2.3 — Google Maps Timeline)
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
                      urgent:(BOOL)urgent
                    outTitle:(NSString **)outTitle
                 outSubtitle:(NSString **)outSubtitle
                     outBody:(NSString **)outBody {
    MNSettings *cfg = [MNSettings shared];
    BOOL leftWrist = (cfg.watchWearMode == MNWatchWearLeftWrist);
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
            [bodyLines addObject:MNBlockWhiteArrow(@"🏁", cfg.watchStyle == MNWatchStyleBlockSquare, leftWrist)];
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
                title = [NSString stringWithFormat:@"%@ %@", maneuver.bandEmoji, actUpper];
                subtitle = dText;
            } else {
                title = [NSString stringWithFormat:@"%@ %@ %@", maneuver.bandEmoji, actUpper, dText];
            }
            [bodyLines addObject:MNBlockWhiteArrow(maneuver.bandEmoji, useSq, leftWrist)];
            if (cfg.showStreetName && street.length > 0) {
                [bodyLines addObject:street];
            }
            break;
        }
        case MNWatchStyleGiant3Line: {
            title = urgent
                ? [NSString stringWithFormat:@"%@%@ %@ • %@", maneuver.bandEmoji, maneuver.bandEmoji, dUpper, maneuver.shortAction.uppercaseString]
                : [NSString stringWithFormat:@"%@ %@ • %@", maneuver.bandEmoji, dUpper, maneuver.shortAction];
            [bodyLines addObject:MNGiant3LineArrow(maneuver.bandEmoji, leftWrist)];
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

    if (cfg.watchStyle != MNWatchStyleTwoSteps && cfg.showNextTurnWhenClose && nextTurn && !nextTurn.isArrival && distBetween > 0 && distBetween <= 150.0) {
        [bodyLines addObject:[NSString stringWithFormat:@"Sau đó (%@): %@ %@", MNFormatDistance(distBetween), nextTurn.bandEmoji, nextTurn.shortAction]];
    }

    if (cfg.showETA && !urgent && summary.length > 0) {
        [bodyLines addObject:summary];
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

// ============================================================================
// Google Maps Post-Turn Straight-Ahead Card ("⬆️ ĐI THẲNG 1.6 km • Rồi ➡️ Rẽ phải...")
// ============================================================================
- (void)pushStraightAheadDistance:(CLLocationDistance)distToNextTurn
                         nextTurn:(MNManeuver *)nextTurn
                    remainSummary:(NSString *)summary {
    MNSettings *cfg = [MNSettings shared];
    BOOL leftWrist = (cfg.watchWearMode == MNWatchWearLeftWrist);
    NSString *dText = MNFormatDistance(distToNextTurn);
    NSString *title = [NSString stringWithFormat:@"⬆️ ĐI THẲNG %@", dText];
    NSMutableArray<NSString *> *bodyLines = [NSMutableArray array];

    if (cfg.watchStyle == MNWatchStyleBlockWhite || cfg.watchStyle == MNWatchStyleBlockSquare) {
        [bodyLines addObject:MNBlockWhiteArrow(@"⬆️", cfg.watchStyle == MNWatchStyleBlockSquare, leftWrist)];
    } else if (cfg.watchStyle == MNWatchStyleGiant3Line) {
        [bodyLines addObject:MNGiant3LineArrow(@"⬆️", leftWrist)];
    }

    if (nextTurn) {
        if (nextTurn.isArrival) {
            [bodyLines addObject:@"Rồi 🏁 Đến đích"];
        } else {
            NSString *rawSt = nextTurn.streetName.length > 0 ? nextTurn.streetName : @"";
            NSString *st = cfg.shortenStreetPrefix ? MNShortenStreet(rawSt) : rawSt;
            if (cfg.showStreetName && st.length > 0 && ![st isEqualToString:nextTurn.shortAction]) {
                [bodyLines addObject:[NSString stringWithFormat:@"Rồi %@ %@ %@", nextTurn.bandEmoji, nextTurn.shortAction, st]];
            } else {
                [bodyLines addObject:[NSString stringWithFormat:@"Rồi %@ %@", nextTurn.bandEmoji, nextTurn.shortAction]];
            }
        }
    }

    if (cfg.showETA && summary.length > 0) {
        [bodyLines addObject:summary];
    }

    NSString *body = [bodyLines componentsJoinedByString:@"\n"];
    self.lastSig = [NSString stringWithFormat:@"%@||%@", title, body];
    self.lastSentDate = [NSDate date];
    [self pushRawTitle:title subtitle:nil body:body delay:0];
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
    sample.streetName = @"Đường Lý Tự Trọng";
    sample.instruction = @"Rẽ trái vào Đường Lý Tự Trọng";

    MNManeuver *nxt = [[MNManeuver alloc] init];
    nxt.bandEmoji = @"➡️";
    nxt.shortAction = @"Rẽ phải";
    nxt.streetName = @"Đường Tôn Đức Thắng";

    NSString *title = nil, *subtitle = nil, *body = nil;
    [self buildCardForManeuver:sample
                      nextTurn:nxt
                distToNextTurn:100.0
               distBetweenNext:120.0
                 remainSummary:@"Còn 1.8 km • 5 phút"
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
