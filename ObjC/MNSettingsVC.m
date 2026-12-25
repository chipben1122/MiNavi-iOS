#import "MNSettingsVC.h"

@interface MNSettingsViewController ()
@property (nonatomic, strong) UILabel *previewBadgeLbl;
@property (nonatomic, strong) UILabel *previewTitleLbl;
@property (nonatomic, strong) UILabel *previewSubLbl;
@property (nonatomic, strong) UILabel *previewBodyLbl;
@end

@implementation MNSettingsViewController

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (UIColor *)emerald {
    return [UIColor colorWithRed:0.082 green:0.502 blue:0.239 alpha:1.0];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Cài đặt SEAFNavi";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Xong"
                                                                              style:UIBarButtonItemStyleDone
                                                                             target:self
                                                                             action:@selector(closeSelf)];
    self.navigationItem.rightBarButtonItem.tintColor = [self emerald];
    [self setupLiveWatchPreviewHeader];
    [self refreshPreview];
}

- (void)closeSelf {
    if (self.onSettingsChanged) self.onSettingsChanged();
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)setupLiveWatchPreviewHeader {
    UIView *hdr = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 268)];

    UIView *watchBox = [[UIView alloc] init];
    watchBox.translatesAutoresizingMaskIntoConstraints = NO;
    watchBox.backgroundColor = [UIColor colorWithRed:0.02 green:0.02 blue:0.03 alpha:1.0];
    watchBox.layer.cornerRadius = 24;
    watchBox.layer.borderWidth = 2.0;
    watchBox.layer.borderColor = [UIColor colorWithWhite:0.25 alpha:1.0].CGColor;
    [hdr addSubview:watchBox];

    self.previewBadgeLbl = [[UILabel alloc] init];
    self.previewBadgeLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewBadgeLbl.text = @"⌚ XEM TRƯỚC TRÊN MẶT ĐỒNG HỒ • SEAFNavi";
    self.previewBadgeLbl.font = [UIFont systemFontOfSize:10 weight:UIFontWeightBold];
    self.previewBadgeLbl.textColor = [UIColor colorWithRed:0.45 green:0.90 blue:0.60 alpha:1.0];
    [watchBox addSubview:self.previewBadgeLbl];

    self.previewTitleLbl = [[UILabel alloc] init];
    self.previewTitleLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewTitleLbl.font = [UIFont systemFontOfSize:15 weight:UIFontWeightHeavy];
    self.previewTitleLbl.textColor = [UIColor whiteColor];
    self.previewTitleLbl.numberOfLines = 1;
    [watchBox addSubview:self.previewTitleLbl];

    self.previewSubLbl = [[UILabel alloc] init];
    self.previewSubLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewSubLbl.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    self.previewSubLbl.textColor = [UIColor colorWithRed:0.75 green:0.82 blue:0.90 alpha:1.0];
    self.previewSubLbl.numberOfLines = 1;
    [watchBox addSubview:self.previewSubLbl];

    self.previewBodyLbl = [[UILabel alloc] init];
    self.previewBodyLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewBodyLbl.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightBold];
    self.previewBodyLbl.textColor = [UIColor whiteColor];
    self.previewBodyLbl.numberOfLines = 8;
    [watchBox addSubview:self.previewBodyLbl];

    UIButton *testBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    testBtn.translatesAutoresizingMaskIntoConstraints = NO;
    testBtn.backgroundColor = [self emerald];
    [testBtn setTitle:@"🔔 Rung thử kiểu này lên đồng hồ (2 giây)" forState:UIControlStateNormal];
    [testBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    testBtn.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
    testBtn.layer.cornerRadius = 12;
    [testBtn addTarget:self action:@selector(onTestWatch) forControlEvents:UIControlEventTouchUpInside];
    [hdr addSubview:testBtn];

    [NSLayoutConstraint activateConstraints:@[
        [watchBox.topAnchor constraintEqualToAnchor:hdr.topAnchor constant:12],
        [watchBox.leadingAnchor constraintEqualToAnchor:hdr.leadingAnchor constant:20],
        [watchBox.trailingAnchor constraintEqualToAnchor:hdr.trailingAnchor constant:-20],
        [watchBox.heightAnchor constraintEqualToConstant:194],

        [self.previewBadgeLbl.topAnchor constraintEqualToAnchor:watchBox.topAnchor constant:10],
        [self.previewBadgeLbl.leadingAnchor constraintEqualToAnchor:watchBox.leadingAnchor constant:14],
        [self.previewBadgeLbl.trailingAnchor constraintEqualToAnchor:watchBox.trailingAnchor constant:-14],

        [self.previewTitleLbl.topAnchor constraintEqualToAnchor:self.previewBadgeLbl.bottomAnchor constant:4],
        [self.previewTitleLbl.leadingAnchor constraintEqualToAnchor:watchBox.leadingAnchor constant:14],
        [self.previewTitleLbl.trailingAnchor constraintEqualToAnchor:watchBox.trailingAnchor constant:-14],

        [self.previewSubLbl.topAnchor constraintEqualToAnchor:self.previewTitleLbl.bottomAnchor constant:1],
        [self.previewSubLbl.leadingAnchor constraintEqualToAnchor:watchBox.leadingAnchor constant:14],
        [self.previewSubLbl.trailingAnchor constraintEqualToAnchor:watchBox.trailingAnchor constant:-14],

        [self.previewBodyLbl.topAnchor constraintEqualToAnchor:self.previewSubLbl.bottomAnchor constant:4],
        [self.previewBodyLbl.leadingAnchor constraintEqualToAnchor:watchBox.leadingAnchor constant:14],
        [self.previewBodyLbl.trailingAnchor constraintEqualToAnchor:watchBox.trailingAnchor constant:-14],

        [testBtn.topAnchor constraintEqualToAnchor:watchBox.bottomAnchor constant:10],
        [testBtn.leadingAnchor constraintEqualToAnchor:hdr.leadingAnchor constant:20],
        [testBtn.trailingAnchor constraintEqualToAnchor:hdr.trailingAnchor constant:-20],
        [testBtn.heightAnchor constraintEqualToConstant:44]
    ]];

    self.tableView.tableHeaderView = hdr;
}

- (void)refreshPreview {
    MNSettings *cfg = [MNSettings shared];
    BOOL lw = (cfg.watchWearMode == MNWatchWearLeftWrist);
    self.previewBadgeLbl.text = lw
        ? @"⌚ XEM TRƯỚC • ĐEO TAY TRÁI (Mũi tên xoay 90° CW)"
        : @"⌚ XEM TRƯỚC TRÊN MẶT ĐỒNG HỒ • SEAFNavi";

    MNManeuver *sample = [[MNManeuver alloc] init];
    sample.bandEmoji = @"⬅️";
    sample.shortAction = @"Rẽ trái";
    sample.streetName = @"Đường Nguyễn Huệ";
    sample.instruction = @"Rẽ trái vào Đường Nguyễn Huệ";

    MNManeuver *nxt = [[MNManeuver alloc] init];
    nxt.bandEmoji = @"➡️";
    nxt.shortAction = @"Rẽ phải";
    nxt.streetName = @"Đường Lê Lợi";

    NSString *t = nil, *sub = nil, *b = nil;
    [[MNNotificationManager shared] buildCardForManeuver:sample
                                                nextTurn:nxt
                                          distToNextTurn:100.0
                                         distBetweenNext:120.0
                                           remainSummary:@"Còn 1.8 km • 5 phút"
                                                speedKmh:35
                                                  urgent:NO
                                                outTitle:&t
                                             outSubtitle:&sub
                                                 outBody:&b];
    self.previewTitleLbl.text = t;
    self.previewSubLbl.text = sub;
    self.previewSubLbl.hidden = (sub.length == 0);
    self.previewBodyLbl.text = b;
}

- (void)onTestWatch {
    [[MNNotificationManager shared] requestPermission];
    [[MNNotificationManager shared] sendLiveTestWithCurrentSettings];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Đã gửi tín hiệu thử!"
                                                                message:@"Sau 2 giây đồng hồ Mi Band 9 / Huawei Band 11 sẽ rung và hiển thị đúng mẫu ở khung xem trước."
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

#pragma mark - TableView Sections & Rows

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 5;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 0: return @"1. Cách đeo & Giao diện hiển thị trên Đồng hồ";
        case 1: return @"2. Mốc khoảng cách báo trước ngã rẽ (chọn nhiều)";
        case 2: return @"3. Quy tắc & Chi tiết nội dung thẻ Đồng hồ";
        case 3: return @"4. Bản đồ 2D, Chế độ Pin, Tốc độ thử & Giọng đọc";
        case 4: return @"5. Đồng bộ Google Maps & Kết nối Đồng hồ";
        default: return nil;
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return 7; // Row 0 = Left-Wrist toggle, Rows 1..6 = 6 watch styles
        case 1: return 6;
        case 2: return 8; // Row 0 = Turn-only switch, Rows 1..6 = content switches, Row 7 = cooldown
        case 3: return 8; // Light/Dark + AlwaysOn/BatterySaver + SimSpeed + Voice + VoiceSpeed + AutoStart
        case 4: return 6;
        default: return 0;
    }
}

- (UISwitch *)makeSwitchWithTag:(NSInteger)tag isOn:(BOOL)on {
    UISwitch *sw = [[UISwitch alloc] init];
    sw.on = on;
    sw.onTintColor = [self emerald];
    sw.tag = tag;
    [sw addTarget:self action:@selector(onSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    return sw;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)ip {
    MNSettings *cfg = [MNSettings shared];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.tintColor = [self emerald];
    cell.textLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;

    if (ip.section == 0) {
        if (ip.row == 0) {
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = @"🏍️ Đeo đồng hồ tay trái (Xoay mũi tên 90°)";
            cell.detailTextLabel.text = @"Liếc cổ tay trái cầm ghi-đông thấy đúng hướng bẻ lái";
            cell.accessoryView = [self makeSwitchWithTag:50 isOn:(cfg.watchWearMode == MNWatchWearLeftWrist)];
        } else {
            MNWatchStyle st = (MNWatchStyle)(ip.row - 1);
            cell.textLabel.text = [cfg watchStyleTitle:st];
            cell.accessoryType = (cfg.watchStyle == st) ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        }
    } else if (ip.section == 1) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        NSArray<NSString *> *labels = @[
            @"Cách ngã rẽ 500m (Báo từ xa)",
            @"Cách ngã rẽ 300m (Chuẩn bị sớm)",
            @"Cách ngã rẽ 200m (Chuyển làn)",
            @"Cách ngã rẽ 100m (Sắp rẽ)",
            @"Cách ngã rẽ 50m (Rẽ ngay)",
            @"Cách ngã rẽ 30m (Rẽ gấp trong hẻm)"
        ];
        BOOL vals[6] = {cfg.alert500m, cfg.alert300m, cfg.alert200m, cfg.alert100m, cfg.alert50m, cfg.alert30m};
        cell.textLabel.text = labels[ip.row];
        cell.accessoryView = [self makeSwitchWithTag:(100 + ip.row) isOn:vals[ip.row]];
    } else if (ip.section == 2) {
        if (ip.row == 0) {
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = @"🔕 Chỉ thông báo khi sắp đến điểm rẽ";
            cell.detailTextLabel.text = @"Im lặng hoàn toàn trên đường thẳng, không báo thừa";
            cell.accessoryView = [self makeSwitchWithTag:199 isOn:cfg.onlyNotifyBeforeTurns];
        } else if (ip.row >= 1 && ip.row <= 6) {
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            NSArray<NSString *> *titles = @[
                @"Hiển thị tên đường sắp rẽ vào",
                @"Rút gọn 'Đường ' → 'Đ.' cho gọn màn hình",
                @"Hiển thị Quãng đường & Giờ đến (ETA)",
                @"Báo trước khúc cua kế tiếp (nếu < 150m)",
                @"Báo hướng đi thẳng mới sau khi qua cua",
                @"Hiển thị tốc độ hiện tại (km/h)"
            ];
            BOOL vals[6] = {cfg.showStreetName, cfg.shortenStreetPrefix, cfg.showETA, cfg.showNextTurnWhenClose, cfg.announceAfterTurn, cfg.showSpeedOnWatch};
            cell.textLabel.text = titles[ip.row - 1];
            cell.accessoryView = [self makeSwitchWithTag:(200 + (ip.row - 1)) isOn:vals[ip.row - 1]];
        } else {
            cell.textLabel.text = @"Giãn cách chống lặp rung khi kẹt xe";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"Hiện tại: %ld giây (bấm để đổi 3s / 5s / 8s)", (long)cfg.cooldownSeconds];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
    } else if (ip.section == 3) {
        if (ip.row < 2) {
            MNMapTheme th = (MNMapTheme)ip.row;
            cell.textLabel.text = [cfg mapThemeTitle:th];
            cell.accessoryType = (cfg.mapTheme == th) ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        } else if (ip.row == 2 || ip.row == 3) {
            MNPowerMode pm = (ip.row == 2) ? MNPowerModeAlwaysOn : MNPowerModeBatterySaver;
            cell.textLabel.text = [cfg powerModeTitle:pm];
            cell.detailTextLabel.text = (pm == MNPowerModeBatterySaver)
                ? @"Cho phép tắt màn iPhone bỏ túi • GPS nền tối ưu pin"
                : @"Giữ sáng màn hình iPhone liên tục trong lúc dẫn đường";
            cell.accessoryType = (cfg.powerMode == pm) ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        } else if (ip.row == 4) {
            cell.textLabel.text = @"Tốc độ chế độ Thử lên Band";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"Hiện tại: %@ (bấm đổi 10 / 20 / 35 / 55)", [cfg simSpeedLabel:cfg.simSpeedKmh]];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (ip.row == 5) {
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = @"Bật giọng đọc tiếng Việt (vi-VN)";
            cell.accessoryView = [self makeSwitchWithTag:300 isOn:cfg.voiceEnabled];
        } else if (ip.row == 6) {
            NSArray<NSString *> *spds = @[@"Chậm (rõ từng chữ)", @"Vừa (mặc định)", @"Nhanh"];
            cell.textLabel.text = @"Tốc độ giọng đọc tiếng Việt";
            cell.detailTextLabel.text = spds[MIN(2, MAX(0, cfg.voiceSpeedLevel))];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else {
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.text = @"Tự chạy dẫn đường khi nhận từ Google Maps";
            cell.accessoryView = [self makeSwitchWithTag:301 isOn:cfg.autoStartOnGoogleShare];
        }
    } else if (ip.section == 4) {
        if (ip.row < 3) {
            MNRoutingSource s = (MNRoutingSource)ip.row;
            cell.textLabel.text = [cfg routingSourceTitle:s];
            cell.accessoryType = (cfg.routingSource == s) ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        } else if (ip.row == 3) {
            cell.textLabel.text = @"Google Maps API Key (Chuẩn 100% Xe máy)";
            cell.detailTextLabel.text = cfg.googleAPIKey.length > 10 ? @"Đã nhập Key — Đang dùng Google Routes TWO_WHEELER" : @"Tuỳ chọn (bỏ trống để chạy miễn phí OSRM/Apple)";
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (ip.row == 4) {
            cell.textLabel.text = @"Hướng dẫn bật thông báo Mi Fitness / Huawei Health";
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else {
            cell.textLabel.text = @"Mở Cài đặt quyền Vị trí 'Luôn luôn' trên iPhone";
            cell.textLabel.textColor = [self emerald];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
    }
    return cell;
}

- (void)onSwitchChanged:(UISwitch *)sw {
    MNSettings *cfg = [MNSettings shared];
    switch (sw.tag) {
        case 50:  cfg.watchWearMode = sw.isOn ? MNWatchWearLeftWrist : MNWatchWearNormal; break;
        case 100: cfg.alert500m = sw.isOn; break;
        case 101: cfg.alert300m = sw.isOn; break;
        case 102: cfg.alert200m = sw.isOn; break;
        case 103: cfg.alert100m = sw.isOn; break;
        case 104: cfg.alert50m = sw.isOn; break;
        case 105: cfg.alert30m = sw.isOn; break;
        case 199: cfg.onlyNotifyBeforeTurns = sw.isOn; break;
        case 200: cfg.showStreetName = sw.isOn; break;
        case 201: cfg.shortenStreetPrefix = sw.isOn; break;
        case 202: cfg.showETA = sw.isOn; break;
        case 203: cfg.showNextTurnWhenClose = sw.isOn; break;
        case 204: cfg.announceAfterTurn = sw.isOn; break;
        case 205: cfg.showSpeedOnWatch = sw.isOn; break;
        case 300: cfg.voiceEnabled = sw.isOn; break;
        case 301: cfg.autoStartOnGoogleShare = sw.isOn; break;
    }
    [self refreshPreview];
    if (self.onSettingsChanged) self.onSettingsChanged();
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tableView deselectRowAtIndexPath:ip animated:YES];
    MNSettings *cfg = [MNSettings shared];

    if (ip.section == 0 && ip.row > 0) {
        cfg.watchStyle = (MNWatchStyle)(ip.row - 1);
        [self refreshPreview];
        [tableView reloadSections:[NSIndexSet indexSetWithIndex:0] withRowAnimation:UITableViewRowAnimationNone];
    } else if (ip.section == 2 && ip.row == 7) {
        NSInteger next = (cfg.cooldownSeconds == 3) ? 5 : (cfg.cooldownSeconds == 5 ? 8 : 3);
        cfg.cooldownSeconds = next;
        [tableView reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone];
    } else if (ip.section == 3) {
        if (ip.row < 2) {
            cfg.mapTheme = (MNMapTheme)ip.row;
            [tableView reloadSections:[NSIndexSet indexSetWithIndex:3] withRowAnimation:UITableViewRowAnimationNone];
        } else if (ip.row == 2 || ip.row == 3) {
            cfg.powerMode = (ip.row == 2) ? MNPowerModeAlwaysOn : MNPowerModeBatterySaver;
            [tableView reloadSections:[NSIndexSet indexSetWithIndex:3] withRowAnimation:UITableViewRowAnimationNone];
        } else if (ip.row == 4) {
            NSInteger cur = cfg.simSpeedKmh;
            NSInteger next = (cur == 10) ? 20 : (cur == 20 ? 35 : (cur == 35 ? 55 : 10));
            cfg.simSpeedKmh = next;
            [tableView reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone];
        } else if (ip.row == 6) {
            cfg.voiceSpeedLevel = (cfg.voiceSpeedLevel + 1) % 3;
            [tableView reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone];
        }
    } else if (ip.section == 4) {
        if (ip.row < 3) {
            cfg.routingSource = (MNRoutingSource)ip.row;
            [tableView reloadSections:[NSIndexSet indexSetWithIndex:4] withRowAnimation:UITableViewRowAnimationNone];
        } else if (ip.row == 3) {
            UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Google Maps Routes API Key"
                                                                        message:@"Dán API Key có bật Routes API (Google tặng miễn phí $200/tháng) để dẫn đường chuẩn 100% chế độ Xe máy của Google Maps. Bỏ trống để dùng chế độ miễn phí không cần Key."
                                                                 preferredStyle:UIAlertControllerStyleAlert];
            [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
                tf.placeholder = @"AIzaSy...";
                tf.text = cfg.googleAPIKey;
            }];
            [ac addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
                cfg.googleAPIKey = ac.textFields.firstObject.text ?: @"";
                [tableView reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone];
            }]];
            [ac addAction:[UIAlertAction actionWithTitle:@"Xoá Key" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
                cfg.googleAPIKey = @"";
                [tableView reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone];
            }]];
            [ac addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
            [self presentViewController:ac animated:YES completion:nil];
        } else if (ip.row == 4) {
            NSString *guide =
                @"• Với Xiaomi Mi Band 9: Mở Mi Fitness → Thiết bị → Thông báo ứng dụng → BẬT mục 'Khác (Other)'.\n\n"
                @"• Với Huawei Band 11: Mở HUAWEI Health → Thiết bị → Thông báo → BẬT mục 'Khác (Other)'.\n\n"
                @"• Chia sẻ từ Google Maps: Trong Google Maps bấm 'Chia sẻ chỉ đường' → chọn biểu tượng 'Mở bằng SEAFNavi'!";
            UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Hướng dẫn kết nối SEAFNavi" message:guide preferredStyle:UIAlertControllerStyleAlert];
            [ac addAction:[UIAlertAction actionWithTitle:@"Đã hiểu" style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:ac animated:YES completion:nil];
        } else if (ip.row == 5) {
            NSURL *u = [NSURL URLWithString:UIApplicationOpenSettingsURLString];
            if (u) [[UIApplication sharedApplication] openURL:u options:@{} completionHandler:nil];
        }
    }

    if (self.onSettingsChanged) self.onSettingsChanged();
}

@end
