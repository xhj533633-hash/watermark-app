#import <UIKit/UIKit.h>
#import "WMTemplate.h"

// 编辑页（modal）：拖水印摆位/拉角改大小、混合模式、大小/不透明度、
// 时间段三模式 + 可拖双端点时间条。点「完成」保存模板并回调；
// 点 ✕ 丢弃本次修改（内部操作的是模板副本）。
@interface EditorViewController : UIViewController

- (instancetype)initWithTemplate:(WMTemplate *)template
                        videoURL:(NSURL *)videoURL
                          onDone:(void (^)(WMTemplate *saved))onDone;

@end
