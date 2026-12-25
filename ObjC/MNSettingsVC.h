#import <UIKit/UIKit.h>
#import "MNSettings.h"

@interface MNSettingsViewController : UITableViewController
@property (nonatomic, copy) void (^onSettingsChanged)(void);
@end
