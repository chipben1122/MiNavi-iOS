#import "MNSettings.h"

@implementation MNManeuver
@end

NSString *MNFormatDistance(CLLocationDistance meters) {
    if (meters < 15.0) return @"Ngay đây";
    if (meters < 1000.0) {
        NSInteger r = (NSInteger)(round(meters / 10.0) * 10.0);
        if (r < 10) r = 10;
        return [NSString stringWithFormat:@"%ldm", (long)r];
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
// MNSettings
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
            @"mn.v2.watchStyle": @(MNWatchStyleGiant3Line),
            @"mn.v2.phoneHUDMode": @(MNPhoneHUDMapAuto),
            @"mn.v2.routingSource": @(MNRoutingSourceAuto),
            @"mn.v2.googleAPIKey": @"",
            @"mn.v2.alert500m": @(NO),
            @"mn.v2.alert300m": @(YES),
            @"mn.v2.alert200m": @(YES),
            @"mn.v2.alert100m": @(YES),
            @"mn.v2.alert50m": @(YES),
            @"mn.v2.alert30m": @(NO),
            @"mn.v2.showStreetName": @(YES),
            @"mn.v2.shortenStreet": @(YES),
            @"mn.v2.showETA": @(YES),
            @"mn.v2.showNextTurnClose": @(YES),
            @"mn.v2.announceAfterTurn": @(YES),
            @"mn.v2.showSpeedOnWatch": @(NO),
            @"mn.v2.cooldownSec": @(5),
            @"mn.v2.voiceEnabled": @(YES),
            @"mn.v2.voiceSpeed": @(1),
            @"mn.v2.autoStartShare": @(YES)
        }];
    }
    return self;
}

- (NSUserDefaults *)ud { return [NSUserDefaults standardUserDefaults]; }

- (MNWatchStyle)watchStyle { return (MNWatchStyle)[[self ud] integerForKey:@"mn.v2.watchStyle"]; }
- (void)setWatchStyle:(MNWatchStyle)v { [[self ud] setInteger:v forKey:@"mn.v2.watchStyle"]; }

- (MNPhoneHUDMode)phoneHUDMode { return (MNPhoneHUDMode)[[self ud] integerForKey:@"mn.v2.phoneHUDMode"]; }
- (void)setPhoneHUDMode:(MNPhoneHUDMode)v { [[self ud] setInteger:v forKey:@"mn.v2.phoneHUDMode"]; }

- (MNRoutingSource)routingSource { return (MNRoutingSource)[[self ud] integerForKey:@"mn.v2.routingSource"]; }
- (void)setRoutingSource:(MNRoutingSource)v { [[self ud] setInteger:v forKey:@"mn.v2.routingSource"]; }

- (NSString *)googleAPIKey { return [[self ud] stringForKey:@"mn.v2.googleAPIKey"] ?: @""; }
- (void)setGoogleAPIKey:(NSString *)v { [[self ud] setObject:(v ?: @"") forKey:@"mn.v2.googleAPIKey"]; }

- (BOOL)alert500m { return [[self ud] boolForKey:@"mn.v2.alert500m"]; }
- (void)setAlert500m:(BOOL)v { [[self ud] setBool:v forKey:@"mn.v2.alert500m"]; }

- (BOOL)alert300m { return [[self ud] boolForKey:@"mn.v2.alert300m"]; }
- (void)setAlert300m:(BOOL)v { [[self ud] setBool:v forKey:@"mn.v2.alert300m"]; }

- (BOOL)alert200m { return [[self ud] boolForKey:@"mn.v2.alert200m"]; }
- (void)setAlert200m:(BOOL)v { [[self ud] setBool:v forKey:@"mn.v2.alert200m"]; }

- (BOOL)alert100m { return [[self ud] boolForKey:@"mn.v2.alert100m"]; }
- (void)setAlert100m:(BOOL)v { [[self ud] setBool:v forKey:@"mn.v2.alert100m"]; }

- (BOOL)alert50m { return [[self ud] boolForKey:@"mn.v2.alert50m"]; }
- (void)setAlert50m:(BOOL)v { [[self ud] setBool:v forKey:@"mn.v2.alert50m"]; }

- (BOOL)alert30m { return [[self ud] boolForKey:@"mn.v2.alert30m"]; }
- (void)setAlert30m:(BOOL)v { [[self ud] setBool:v forKey:@"mn.v2.alert30m"]; }

- (BOOL)showStreetName { return [[self ud] boolForKey:@"mn.v2.showStreetName"]; }
- (void)setShowStreetName:(BOOL)v { [[self ud] setBool:v forKey:@"mn.v2.showStreetName"]; }

- (BOOL)shortenStreetPrefix { return [[self ud] boolForKey:@"mn.v2.shortenStreet"]; }
- (void)setShortenStreetPrefix:(BOOL)v { [[self ud] setBool:v forKey:@"mn.v2.shortenStreet"]; }

- (BOOL)showETA { return [[self ud] boolForKey:@"mn.v2.showETA"]; }
- (void)setShowETA:(BOOL)v { [[self ud] setBool:v forKey:@"mn.v2.showETA"]; }

- (BOOL)showNextTurnWhenClose { return [[self ud] boolForKey:@"mn.v2.showNextTurnClose"]; }
- (void)setShowNextTurnWhenClose:(BOOL)v { [[self ud] setBool:v forKey:@"mn.v2.showNextTurnClose"]; }

- (BOOL)announceAfterTurn { return [[self ud] boolForKey:@"mn.v2.announceAfterTurn"]; }
- (void)setAnnounceAfterTurn:(BOOL)v { [[self ud] setBool:v forKey:@"mn.v2.announceAfterTurn"]; }

- (BOOL)showSpeedOnWatch { return [[self ud] boolForKey:@"mn.v2.showSpeedOnWatch"]; }
- (void)setShowSpeedOnWatch:(BOOL)v { [[self ud] setBool:v forKey:@"mn.v2.showSpeedOnWatch"]; }

- (NSInteger)cooldownSeconds {
    NSInteger c = [[self ud] integerForKey:@"mn.v2.cooldownSec"];
    return (c >= 2 && c <= 20) ? c : 5;
}
- (void)setCooldownSeconds:(NSInteger)v { [[self ud] setInteger:v forKey:@"mn.v2.cooldownSec"]; }

- (BOOL)voiceEnabled { return [[self ud] boolForKey:@"mn.v2.voiceEnabled"]; }
- (void)setVoiceEnabled:(BOOL)v { [[self ud] setBool:v forKey:@"mn.v2.voiceEnabled"]; }

- (NSInteger)voiceSpeedLevel { return [[self ud] integerForKey:@"mn.v2.voiceSpeed"]; }
- (void)setVoiceSpeedLevel:(NSInteger)v { [[self ud] setInteger:v forKey:@"mn.v2.voiceSpeed"]; }

- (BOOL)autoStartOnGoogleShare { return [[self ud] boolForKey:@"mn.v2.autoStartShare"]; }
- (void)setAutoStartOnGoogleShare:(BOOL)v { [[self ud] setBool:v forKey:@"mn.v2.autoStartShare"]; }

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
        case MNWatchStyleGiant3Line:  return @"Khổng lồ 3 dòng (Vector ◀━━━━)";
        case MNWatchStyleDoubleBold:  return @"Mũi tên kép + Chữ lớn 2 dòng";
        case MNWatchStyleTripleEmoji: return @"Cụm 3 mũi tên màu (⬅️⬅️⬅️)";
        case MNWatchStyleTwoSteps:    return @"Hiện 2 khúc cua liên tiếp";
        case MNWatchStyleMinimal:     return @"Siêu tối giản (Gọn nhất)";
    }
}

- (NSString *)phoneHUDTitle:(MNPhoneHUDMode)mode {
    switch (mode) {
        case MNPhoneHUDMapAuto:       return @"Bản đồ 3D (Tự động Sáng/Tối)";
        case MNPhoneHUDMapDark:       return @"Bản đồ 3D (Nền tối ban đêm)";
        case MNPhoneHUDSimpleBigText: return @"Chữ Siêu To (Simple HUD)";
    }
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
// MNNotificationManager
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
                     outBody:(NSString **)outBody {
    MNSettings *cfg = [MNSettings shared];
    NSString *dUpper = [MNFormatDistance(distToTurn) uppercaseString];
    NSString *rawStreet = maneuver.streetName.length > 0 ? maneuver.streetName : maneuver.instruction;
    NSString *street = cfg.shortenStreetPrefix ? MNShortenStreet(rawStreet) : rawStreet;

    NSString *title = @"";
    NSMutableArray<NSString *> *bodyLines = [NSMutableArray array];

    if (maneuver.isArrival) {
        title = @"🏁🏁  ĐÃ ĐẾN NƠI!";
        if (street.length > 0) [bodyLines addObject:street];
        *outTitle = title;
        *outBody = [bodyLines componentsJoinedByString:@"\n"];
        return;
    }

    switch (cfg.watchStyle) {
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
        case MNWatchStyleTripleEmoji: {
            title = [NSString stringWithFormat:@"%@%@%@  %@", maneuver.bandEmoji, maneuver.bandEmoji, maneuver.bandEmoji, dUpper];
            [bodyLines addObject:(urgent ? [NSString stringWithFormat:@"%@ NGAY!", maneuver.shortAction.uppercaseString] : maneuver.shortAction.uppercaseString)];
            if (cfg.showStreetName && street.length > 0) [bodyLines addObject:street];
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
    NSString *body = nil;
    [self buildCardForManeuver:maneuver
                      nextTurn:nextTurn
                distToNextTurn:distToTurn
               distBetweenNext:distBetween
                 remainSummary:summary
                      speedKmh:speedKmh
                        urgent:urgent
                      outTitle:&title
                       outBody:&body];

    NSTimeInterval cooldown = (NSTimeInterval)[MNSettings shared].cooldownSeconds;
    NSString *sig = [NSString stringWithFormat:@"%@|%@", title, body];
    if (!force && [[NSDate date] timeIntervalSinceDate:self.lastSentDate] < cooldown && !urgent) {
        return;
    }
    if (!force && [sig isEqualToString:self.lastSig] && [[NSDate date] timeIntervalSinceDate:self.lastSentDate] < cooldown * 2.0) {
        return;
    }
    self.lastSig = sig;
    self.lastSentDate = [NSDate date];
    [self pushRawTitle:title body:body delay:0];
}

- (void)pushRawTitle:(NSString *)title body:(NSString *)body delay:(NSTimeInterval)delay {
    NSArray<NSString *> *slots = @[@"minavi.turn.0", @"minavi.turn.1"];
    UNUserNotificationCenter *center = [UNUserNotificationCenter currentNotificationCenter];
    [center removeDeliveredNotificationsWithIdentifiers:slots];

    UNMutableNotificationContent *content = [[UNMutableNotificationContent alloc] init];
    content.title = title ?: @"MiNavi";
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
    sample.streetName = @"Đường Lê Lợi";
    sample.instruction = @"Rẽ trái vào Đường Lê Lợi";

    MNManeuver *nxt = [[MNManeuver alloc] init];
    nxt.bandEmoji = @"➡️";
    nxt.shortAction = @"Rẽ phải";
    nxt.streetName = @"Đường Pasteur";

    NSString *title = nil, *body = nil;
    [self buildCardForManeuver:sample
                      nextTurn:nxt
                distToNextTurn:100.0
               distBetweenNext:120.0
                 remainSummary:@"Còn 1.8 km • 5 phút"
                      speedKmh:35
                        urgent:NO
                      outTitle:&title
                       outBody:&body];
    [self pushRawTitle:title body:body delay:2.0];
}

- (void)clearAlerts {
    NSArray<NSString *> *slots = @[@"minavi.turn.0", @"minavi.turn.1"];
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
