#import "RootViewController.h"
#import "EditorViewController.h"
#import "WMTemplate.h"
#import "WMExporter.h"
#import "WMGlass.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreImage/CoreImage.h>
#import <Photos/Photos.h>
#import <PhotosUI/PhotosUI.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#pragma mark - 视频格子

@interface WMVideoCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *thumbView;
@property (nonatomic, strong) UILabel *durationLabel;
@end

@implementation WMVideoCell

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _thumbView = [[UIImageView alloc] initWithFrame:self.contentView.bounds];
        _thumbView.contentMode = UIViewContentModeScaleAspectFill;
        _thumbView.clipsToBounds = YES;
        _thumbView.backgroundColor = [UIColor colorWithWhite:0.92 alpha:1];
        _thumbView.layer.cornerRadius = 10;
        _thumbView.layer.cornerCurve = kCACornerCurveContinuous;
        _thumbView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self.contentView addSubview:_thumbView];
        _durationLabel = [[UILabel alloc] init];
        _durationLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
        _durationLabel.textColor = [UIColor whiteColor];
        _durationLabel.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
        _durationLabel.layer.cornerRadius = 6;
        _durationLabel.clipsToBounds = YES;
        _durationLabel.textAlignment = NSTextAlignmentCenter;
        [self.contentView addSubview:_durationLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.thumbView.frame = self.contentView.bounds;
    CGSize s = [self.durationLabel sizeThatFits:CGSizeMake(80, 20)];
    self.durationLabel.frame = CGRectMake(6, self.contentView.bounds.size.height - 24,
                                          s.width + 10, 18);
}

@end

#pragma mark - 视频条目（相册直读 / 文件副本两种来源）

@interface WMVideoItem : NSObject
@property (nonatomic, copy) NSString *assetIdentifier; // 相册直读：PHAsset localIdentifier
@property (nonatomic, strong) NSURL *fileURL;          // 文件来源：沙盒副本
@property (nonatomic, copy) NSString *displayName;
@property (nonatomic) NSTimeInterval duration;         // 已知时长，0 = 未知
- (NSString *)cacheKey;
@end

@implementation WMVideoItem
- (NSString *)cacheKey {
    return self.assetIdentifier ?: self.fileURL.path ?: self.displayName ?: @"";
}
@end

#pragma mark - 导出设置 sheet

@interface WMSettingsViewController : UIViewController
@property (nonatomic, strong) WMTemplate *work;
@property (nonatomic, copy) void (^onDone)(WMTemplate *);
@end

@implementation WMSettingsViewController

- (UILabel *)makeLabel:(NSString *)text bold:(BOOL)bold {
    UILabel *l = [[UILabel alloc] init];
    l.text = text;
    l.font = bold ? [UIFont boldSystemFontOfSize:15] : [UIFont systemFontOfSize:15];
    l.textColor = [UIColor labelColor];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    return l;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor whiteColor];
    self.title = @"导出设置";
    __weak typeof(self) weakSelf = self;
    UIButton *doneBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [doneBtn setTitle:@"完成" forState:UIControlStateNormal];
    doneBtn.titleLabel.font = [UIFont boldSystemFontOfSize:17];
    [doneBtn setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
    [doneBtn addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        [weakSelf.work save];
        if (weakSelf.onDone) weakSelf.onDone(weakSelf.work);
        [weakSelf dismissViewControllerAnimated:YES completion:nil];
    }] forControlEvents:UIControlEventTouchUpInside];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithCustomView:doneBtn];

    UILabel *codecTitle = [self makeLabel:@"编码" bold:YES];
    UISegmentedControl *codecSeg = [[UISegmentedControl alloc]
        initWithItems:@[@"HEVC（更小）", @"H.264（通用）"]];
    codecSeg.selectedSegmentIndex = self.work.codec;
    codecSeg.translatesAutoresizingMaskIntoConstraints = NO;
    [codecSeg addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        weakSelf.work.codec = codecSeg.selectedSegmentIndex;
    }] forControlEvents:UIControlEventValueChanged];

    UILabel *sizeTitle = [self makeLabel:@"体积" bold:YES];
    UISegmentedControl *sizeSeg = [[UISegmentedControl alloc]
        initWithItems:@[@"约等于原片", @"原片码率", @"高质量"]];
    sizeSeg.selectedSegmentIndex = self.work.sizeMode;
    sizeSeg.translatesAutoresizingMaskIntoConstraints = NO;
    [sizeSeg addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        weakSelf.work.sizeMode = sizeSeg.selectedSegmentIndex;
    }] forControlEvents:UIControlEventValueChanged];

    UILabel *saveTitle = [self makeLabel:@"保存到" bold:YES];
    UISegmentedControl *saveSeg = [[UISegmentedControl alloc]
        initWithItems:@[@"相册", @"文件"]];
    saveSeg.selectedSegmentIndex = self.work.saveTarget;
    saveSeg.translatesAutoresizingMaskIntoConstraints = NO;
    [saveSeg addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        weakSelf.work.saveTarget = saveSeg.selectedSegmentIndex;
    }] forControlEvents:UIControlEventValueChanged];

    UILabel *note = [self makeLabel:@"默认成品直接存入相册，沙盒里不留副本；选「文件」则留在「文件 → 我的 iPhone → 批量水印 → Output」。原视频不动。约等于原片 = 输出码率封顶原片 80%。"
                               bold:NO];
    note.font = [UIFont systemFontOfSize:13];
    note.textColor = [UIColor secondaryLabelColor];
    note.numberOfLines = 0;

    for (UIView *v in @[codecTitle, codecSeg, sizeTitle, sizeSeg, saveTitle, saveSeg, note])
        [self.view addSubview:v];

    UILayoutGuide *m = self.view.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [codecTitle.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:20],
        [codecTitle.leadingAnchor constraintEqualToAnchor:m.leadingAnchor],
        [codecSeg.topAnchor constraintEqualToAnchor:codecTitle.bottomAnchor constant:10],
        [codecSeg.leadingAnchor constraintEqualToAnchor:m.leadingAnchor],
        [codecSeg.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],

        [sizeTitle.topAnchor constraintEqualToAnchor:codecSeg.bottomAnchor constant:26],
        [sizeTitle.leadingAnchor constraintEqualToAnchor:m.leadingAnchor],
        [sizeSeg.topAnchor constraintEqualToAnchor:sizeTitle.bottomAnchor constant:10],
        [sizeSeg.leadingAnchor constraintEqualToAnchor:m.leadingAnchor],
        [sizeSeg.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],

        [saveTitle.topAnchor constraintEqualToAnchor:sizeSeg.bottomAnchor constant:26],
        [saveTitle.leadingAnchor constraintEqualToAnchor:m.leadingAnchor],
        [saveSeg.topAnchor constraintEqualToAnchor:saveTitle.bottomAnchor constant:10],
        [saveSeg.leadingAnchor constraintEqualToAnchor:m.leadingAnchor],
        [saveSeg.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],

        [note.topAnchor constraintEqualToAnchor:saveSeg.bottomAnchor constant:26],
        [note.leadingAnchor constraintEqualToAnchor:m.leadingAnchor],
        [note.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],
    ]];
}

@end

#pragma mark - 批量页

@interface RootViewController () <UICollectionViewDataSource, UICollectionViewDelegate,
    PHPickerViewControllerDelegate, UIDocumentPickerDelegate>
@property (nonatomic, strong) WMTemplate *template;
@property (nonatomic, strong) NSMutableArray<WMVideoItem *> *videos;
@property (nonatomic, strong) NSCache<NSString *, UIImage *> *thumbCache;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *durationCache;
@property (nonatomic, strong) UIImageView *watermarkThumb;
@property (nonatomic, strong) UILabel *watermarkNameLabel;
@property (nonatomic, strong) UILabel *summaryLabel;
@property (nonatomic, strong) UILabel *countLabel;
@property (nonatomic, strong) UIButton *clearButton;
@property (nonatomic, strong) UICollectionView *grid;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, strong) UIButton *startButton;
@property (nonatomic) BOOL pickingWatermark;
@property (nonatomic) BOOL photosDirectAllowed; // 本次相册选择是否拿到直读权限
// 处理进度
@property (nonatomic, strong) UIView *progressOverlay;
@property (nonatomic, strong) UILabel *batchLabel;
@property (nonatomic, strong) UIProgressView *batchBar;
@property (nonatomic, strong) UILabel *currentLabel;
@property (nonatomic, strong) UIProgressView *currentBar;
@property (nonatomic, strong) WMExportJob *currentJob;
@property (nonatomic) BOOL batchCancelled;
@end

@implementation RootViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor whiteColor];
    self.title = @"批量水印";
    self.navigationController.navigationBar.prefersLargeTitles = YES;
    self.template = [WMTemplate loadTemplate];
    self.videos = [NSMutableArray array];
    self.thumbCache = [[NSCache alloc] init];
    self.durationCache = [NSMutableDictionary dictionary];

    __weak typeof(self) weakSelf = self;
    UIBarButtonItem *settingsItem = [[UIBarButtonItem alloc]
        initWithImage:[UIImage systemImageNamed:@"gearshape"]
                style:UIBarButtonItemStylePlain
               target:self
               action:@selector(openSettings)];
    settingsItem.tintColor = [UIColor labelColor];
    self.navigationItem.rightBarButtonItem = settingsItem;

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:scroll];
    UIView *content = [[UIView alloc] init];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:content];
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [content.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor],
        [content.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor],
        [content.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor],
        [content.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor],
        [content.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor],
    ]];

    UILabel *subtitle = [[UILabel alloc] init];
    subtitle.text = @"选视频 → 调一次 → 整批导出";
    subtitle.font = [UIFont systemFontOfSize:13];
    subtitle.textColor = [UIColor secondaryLabelColor];
    subtitle.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:subtitle];

    UIButton *addPhotos = [self makeAddButton:@"＋ 从相册添加" action:^{
        [weakSelf pickVideosFromPhotos];
    }];
    UIButton *addFiles = [self makeAddButton:@"＋ 从文件添加" action:^{
        [weakSelf pickVideosFromFiles];
    }];
    [content addSubview:addPhotos];
    [content addSubview:addFiles];

    // 水印模板行
    UIView *wmRow = [[UIView alloc] init];
    wmRow.backgroundColor = [UIColor colorWithWhite:0.96 alpha:1];
    wmRow.layer.cornerRadius = 16;
    wmRow.layer.cornerCurve = kCACornerCurveContinuous;
    wmRow.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:wmRow];
    UITapGestureRecognizer *rowTap = [[UITapGestureRecognizer alloc]
        initWithTarget:self action:@selector(openEditor)];
    [wmRow addGestureRecognizer:rowTap];

    self.watermarkThumb = [[UIImageView alloc] init];
    self.watermarkThumb.contentMode = UIViewContentModeScaleAspectFit;
    self.watermarkThumb.backgroundColor = [UIColor whiteColor];
    self.watermarkThumb.layer.cornerRadius = 10;
    self.watermarkThumb.layer.cornerCurve = kCACornerCurveContinuous;
    self.watermarkThumb.clipsToBounds = YES;
    self.watermarkThumb.userInteractionEnabled = YES;
    self.watermarkThumb.translatesAutoresizingMaskIntoConstraints = NO;
    [wmRow addSubview:self.watermarkThumb];
    // 点缩略图换水印图（UIMenu），点行其余位置进编辑
    UIButton *thumbButton = [UIButton buttonWithType:UIButtonTypeCustom];
    thumbButton.translatesAutoresizingMaskIntoConstraints = NO;
    thumbButton.showsMenuAsPrimaryAction = YES;
    thumbButton.menu = [UIMenu menuWithTitle:@"更换水印图" children:@[
        [UIAction actionWithTitle:@"从相册选" image:[UIImage systemImageNamed:@"photo"]
                       identifier:nil
                          handler:^(__kindof UIAction *a) { [weakSelf pickWatermarkFromPhotos]; }],
        [UIAction actionWithTitle:@"从文件选" image:[UIImage systemImageNamed:@"folder"]
                       identifier:nil
                          handler:^(__kindof UIAction *a) { [weakSelf pickWatermarkFromFiles]; }],
    ]];
    [wmRow addSubview:thumbButton];

    self.watermarkNameLabel = [[UILabel alloc] init];
    self.watermarkNameLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    self.watermarkNameLabel.textColor = [UIColor labelColor];
    self.watermarkNameLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [wmRow addSubview:self.watermarkNameLabel];

    self.summaryLabel = [[UILabel alloc] init];
    self.summaryLabel.font = [UIFont systemFontOfSize:13];
    self.summaryLabel.textColor = [UIColor secondaryLabelColor];
    self.summaryLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [wmRow addSubview:self.summaryLabel];

    UILabel *editLabel = [[UILabel alloc] init];
    editLabel.text = @"编辑 ›";
    editLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
    editLabel.textColor = [UIColor labelColor];
    editLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [wmRow addSubview:editLabel];

    self.countLabel = [[UILabel alloc] init];
    self.countLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    self.countLabel.textColor = [UIColor labelColor];
    self.countLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:self.countLabel];

    self.clearButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.clearButton setTitle:@"清空" forState:UIControlStateNormal];
    self.clearButton.titleLabel.font = [UIFont systemFontOfSize:14];
    [self.clearButton setTitleColor:[UIColor secondaryLabelColor]
                           forState:UIControlStateNormal];
    self.clearButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.clearButton addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        [weakSelf clearAllVideos];
    }] forControlEvents:UIControlEventTouchUpInside];
    [content addSubview:self.clearButton];

    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.minimumInteritemSpacing = 6;
    layout.minimumLineSpacing = 6;
    self.grid = [[UICollectionView alloc] initWithFrame:CGRectZero
                                   collectionViewLayout:layout];
    self.grid.backgroundColor = [UIColor clearColor];
    self.grid.dataSource = self;
    self.grid.delegate = self;
    self.grid.scrollEnabled = NO;
    self.grid.translatesAutoresizingMaskIntoConstraints = NO;
    [self.grid registerClass:[WMVideoCell class] forCellWithReuseIdentifier:@"cell"];
    [content addSubview:self.grid];

    self.emptyLabel = [[UILabel alloc] init];
    self.emptyLabel.text = @"还没有视频，点上面添加\n长按格子可删除单个";
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.font = [UIFont systemFontOfSize:14];
    self.emptyLabel.textColor = [UIColor secondaryLabelColor];
    self.emptyLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:self.emptyLabel];

    // 底部玻璃胶囊（控制层才上玻璃；按钮文字加粗不黑底）
    UIVisualEffectView *glass = WMGlassView(27, YES);
    glass.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:glass];
    self.startButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.startButton.titleLabel.font = [UIFont boldSystemFontOfSize:16];
    [self.startButton setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
    [self.startButton setTitleColor:[UIColor secondaryLabelColor]
                           forState:UIControlStateDisabled];
    self.startButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.startButton addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        [weakSelf startBatch];
    }] forControlEvents:UIControlEventTouchUpInside];
    [glass.contentView addSubview:self.startButton];

    UILayoutGuide *m = content.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [subtitle.topAnchor constraintEqualToAnchor:content.topAnchor constant:4],
        [subtitle.leadingAnchor constraintEqualToAnchor:m.leadingAnchor],

        [addPhotos.topAnchor constraintEqualToAnchor:subtitle.bottomAnchor constant:16],
        [addPhotos.leadingAnchor constraintEqualToAnchor:m.leadingAnchor],
        [addPhotos.heightAnchor constraintEqualToConstant:50],
        [addFiles.topAnchor constraintEqualToAnchor:addPhotos.topAnchor],
        [addFiles.leadingAnchor constraintEqualToAnchor:addPhotos.trailingAnchor constant:10],
        [addFiles.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],
        [addFiles.widthAnchor constraintEqualToAnchor:addPhotos.widthAnchor],
        [addFiles.heightAnchor constraintEqualToConstant:50],

        [wmRow.topAnchor constraintEqualToAnchor:addPhotos.bottomAnchor constant:16],
        [wmRow.leadingAnchor constraintEqualToAnchor:m.leadingAnchor],
        [wmRow.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],
        [wmRow.heightAnchor constraintEqualToConstant:72],
        [self.watermarkThumb.leadingAnchor constraintEqualToAnchor:wmRow.leadingAnchor constant:12],
        [self.watermarkThumb.centerYAnchor constraintEqualToAnchor:wmRow.centerYAnchor],
        [self.watermarkThumb.widthAnchor constraintEqualToConstant:48],
        [self.watermarkThumb.heightAnchor constraintEqualToConstant:48],
        [thumbButton.leadingAnchor constraintEqualToAnchor:self.watermarkThumb.leadingAnchor],
        [thumbButton.trailingAnchor constraintEqualToAnchor:self.watermarkThumb.trailingAnchor],
        [thumbButton.topAnchor constraintEqualToAnchor:self.watermarkThumb.topAnchor],
        [thumbButton.bottomAnchor constraintEqualToAnchor:self.watermarkThumb.bottomAnchor],
        [self.watermarkNameLabel.leadingAnchor constraintEqualToAnchor:self.watermarkThumb.trailingAnchor constant:12],
        [self.watermarkNameLabel.topAnchor constraintEqualToAnchor:wmRow.topAnchor constant:14],
        [self.watermarkNameLabel.trailingAnchor constraintEqualToAnchor:editLabel.leadingAnchor constant:-8],
        [self.summaryLabel.leadingAnchor constraintEqualToAnchor:self.watermarkNameLabel.leadingAnchor],
        [self.summaryLabel.topAnchor constraintEqualToAnchor:self.watermarkNameLabel.bottomAnchor constant:4],
        [self.summaryLabel.trailingAnchor constraintEqualToAnchor:editLabel.leadingAnchor constant:-8],
        [editLabel.trailingAnchor constraintEqualToAnchor:wmRow.trailingAnchor constant:-14],
        [editLabel.centerYAnchor constraintEqualToAnchor:wmRow.centerYAnchor],

        [self.countLabel.topAnchor constraintEqualToAnchor:wmRow.bottomAnchor constant:20],
        [self.countLabel.leadingAnchor constraintEqualToAnchor:m.leadingAnchor],
        [self.clearButton.centerYAnchor constraintEqualToAnchor:self.countLabel.centerYAnchor],
        [self.clearButton.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],

        [self.grid.topAnchor constraintEqualToAnchor:self.countLabel.bottomAnchor constant:10],
        [self.grid.leadingAnchor constraintEqualToAnchor:m.leadingAnchor],
        [self.grid.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],
        [self.grid.heightAnchor constraintEqualToConstant:120],

        [self.emptyLabel.topAnchor constraintEqualToAnchor:self.grid.topAnchor constant:24],
        [self.emptyLabel.centerXAnchor constraintEqualToAnchor:content.centerXAnchor],

        [content.bottomAnchor constraintEqualToAnchor:self.grid.bottomAnchor constant:120],

        [glass.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [glass.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [glass.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-12],
        [glass.heightAnchor constraintEqualToConstant:54],
        [self.startButton.leadingAnchor constraintEqualToAnchor:glass.contentView.leadingAnchor],
        [self.startButton.trailingAnchor constraintEqualToAnchor:glass.contentView.trailingAnchor],
        [self.startButton.topAnchor constraintEqualToAnchor:glass.contentView.topAnchor],
        [self.startButton.bottomAnchor constraintEqualToAnchor:glass.contentView.bottomAnchor],
    ]];

    [self refreshBatchUI];
}

- (UIButton *)makeAddButton:(NSString *)title action:(void (^)(void))action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    [b setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
    b.backgroundColor = [UIColor colorWithWhite:0.96 alpha:1];
    b.layer.cornerRadius = 16;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [b addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) { action(); }]
        forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)refreshBatchUI {
    BOOL hasWM = [WMTemplate hasWatermarkImage];
    self.watermarkThumb.image = hasWM
        ? [UIImage imageWithContentsOfFile:[WMTemplate watermarkImagePath]] : nil;
    self.watermarkNameLabel.text = hasWM ? self.template.watermarkName : @"点左侧图标选水印图";
    self.summaryLabel.text = [self.template summaryText];
    self.countLabel.text = [NSString stringWithFormat:@"已选 %lu 个视频",
                            (unsigned long)self.videos.count];
    self.clearButton.hidden = self.videos.count == 0;
    self.emptyLabel.hidden = self.videos.count > 0;
    [self.startButton setTitle:[NSString stringWithFormat:@"开始批量处理（%lu）",
                                (unsigned long)self.videos.count]
                      forState:UIControlStateNormal];
    self.startButton.enabled = hasWM && self.videos.count > 0;
    // 网格高度随行数
    NSInteger rows = (self.videos.count + 3) / 4;
    CGFloat w = self.view.bounds.size.width - 40;
    CGFloat cellW = (w - 18) / 4;
    CGFloat cellH = cellW * 4 / 3;
    CGFloat gridH = rows > 0 ? rows * cellH + (rows - 1) * 6 : 120;
    for (NSLayoutConstraint *c in self.grid.constraints) {
        if (c.firstAttribute == NSLayoutAttributeHeight) c.constant = gridH;
    }
    [self.grid reloadData];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UICollectionViewFlowLayout *layout =
        (UICollectionViewFlowLayout *)self.grid.collectionViewLayout;
    CGFloat w = self.grid.bounds.size.width;
    if (w > 0) {
        CGFloat cellW = (w - 18) / 4;
        layout.itemSize = CGSizeMake(cellW, cellW * 4 / 3);
    }
}

#pragma mark - 选择器

- (void)pickVideosFromPhotos {
    self.pickingWatermark = NO;
    __weak typeof(self) weakSelf = self;
    // 相册直读需要读权限：拿到权限后用 initWithPhotoLibrary 构造选择器，
    // 结果带 assetIdentifier，只存引用不拷贝；被拒则回退拷贝导入并说明。
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelReadWrite
                                               handler:^(PHAuthorizationStatus status) {
        dispatch_async(dispatch_get_main_queue(), ^{
            BOOL direct = (status == PHAuthorizationStatusAuthorized);
            weakSelf.photosDirectAllowed = direct;
            PHPickerConfiguration *config = direct
                ? [[PHPickerConfiguration alloc]
                      initWithPhotoLibrary:[PHPhotoLibrary sharedPhotoLibrary]]
                : [[PHPickerConfiguration alloc] init];
            config.selectionLimit = 0;
            config.filter = [PHPickerFilter videosFilter];
            PHPickerViewController *picker = [[PHPickerViewController alloc]
                initWithConfiguration:config];
            picker.delegate = weakSelf;
            [weakSelf presentViewController:picker animated:YES completion:nil];
        });
    }];
}

- (void)pickWatermarkFromPhotos {
    self.pickingWatermark = YES;
    PHPickerConfiguration *config = [[PHPickerConfiguration alloc] init];
    config.selectionLimit = 1;
    config.filter = [PHPickerFilter imagesFilter];
    PHPickerViewController *picker = [[PHPickerViewController alloc]
        initWithConfiguration:config];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)pickVideosFromFiles {
    self.pickingWatermark = NO;
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:@[UTTypeMovie, UTTypeVideo, UTTypeMPEG4Movie, UTTypeQuickTimeMovie]
                            asCopy:YES];
    picker.allowsMultipleSelection = YES;
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)pickWatermarkFromFiles {
    self.pickingWatermark = YES;
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:@[UTTypePNG, UTTypeImage] asCopy:YES];
    picker.allowsMultipleSelection = NO;
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

// 导入副本到 Documents/Imported，避开文件夹原位授权
- (NSURL *)copyIntoInbox:(NSURL *)srcURL {
    NSString *inbox = [WMExporter inboxDirectory];
    NSString *stamp = [NSString stringWithFormat:@"%lld_%u",
                       (long long)([[NSDate date] timeIntervalSince1970] * 1000),
                       arc4random_uniform(100000)];
    NSString *name = [NSString stringWithFormat:@"%@_%@",
                      stamp, srcURL.lastPathComponent ?: @"video.mp4"];
    NSString *dst = [inbox stringByAppendingPathComponent:name];
    NSError *err = nil;
    if (![[NSFileManager defaultManager] copyItemAtPath:srcURL.path toPath:dst error:&err])
        return nil;
    return [NSURL fileURLWithPath:dst];
}

- (void)applyWatermarkImage:(UIImage *)image name:(NSString *)name {
    NSData *png = UIImagePNGRepresentation(image);
    if (!png) return;
    [png writeToFile:[WMTemplate watermarkImagePath] atomically:YES];
    if (name.length) self.template.watermarkName = name;
    [self.template save];
    [self refreshBatchUI];
}

- (void)picker:(PHPickerViewController *)picker
    didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    if (results.count == 0) return;
    __weak typeof(self) weakSelf = self;
    if (self.pickingWatermark) {
        NSItemProvider *provider = results.firstObject.itemProvider;
        if ([provider canLoadObjectOfClass:[UIImage class]]) {
            [provider loadObjectOfClass:[UIImage class]
                      completionHandler:^(id<NSItemProviderReading> object, NSError *error) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if ([object isKindOfClass:[UIImage class]])
                        [weakSelf applyWatermarkImage:(UIImage *)object name:@"watermark.png"];
                });
            }];
        }
        return;
    }
    // 相册直读：有 assetIdentifier 的只存引用，立刻进网格，不拷贝。
    // 没有的（权限被拒/受限）回退拷贝导入，完成后弹窗说明原因。
    NSMutableArray<PHPickerResult *> *fallback = [NSMutableArray array];
    for (PHPickerResult *result in results) {
        NSString *identifier = result.assetIdentifier;
        PHAsset *phAsset = nil;
        if (self.photosDirectAllowed && identifier.length) {
            phAsset = [PHAsset fetchAssetsWithLocalIdentifiers:@[identifier]
                                                       options:nil].firstObject;
        }
        if (phAsset) {
            WMVideoItem *item = [[WMVideoItem alloc] init];
            item.assetIdentifier = identifier;
            item.duration = phAsset.duration;
            item.displayName = [self displayNameForPHAsset:phAsset];
            [self.videos addObject:item];
        } else {
            [fallback addObject:result];
        }
    }
    [self refreshBatchUI];
    if (fallback.count == 0) return;

    NSString *fallbackReason = self.photosDirectAllowed
        ? @"有视频拿不到相册直读引用，已改用拷贝导入（要等拷贝完）。"
        : @"没有相册读取权限，无法直读，已改用拷贝导入（要等拷贝完）。在「设置 → 隐私 → 照片」里允许「批量水印」访问所有照片后，下次选视频就不用拷贝了。";
    self.countLabel.text = [NSString stringWithFormat:@"正在导入 %lu 个视频…",
                            (unsigned long)fallback.count];
    __block NSInteger pending = fallback.count;
    __block NSInteger failed = 0;
    __block NSString *failReason = nil;
    void (^finishOne)(BOOL, NSString *) = ^(BOOL ok, NSString *reason) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!ok) { failed++; if (reason.length) failReason = reason; }
            if (--pending == 0) {
                [weakSelf refreshBatchUI];
                NSMutableString *msg = [NSMutableString stringWithString:fallbackReason];
                if (failed > 0)
                    [msg appendFormat:@"\n另有 %ld 个视频没导入成功。%@",
                        (long)failed, failReason ?: @""];
                [weakSelf showAlert:msg];
            }
        });
    };
    for (PHPickerResult *result in fallback) {
        NSItemProvider *provider = result.itemProvider;
        NSString *typeID = nil;
        for (NSString *candidate in provider.registeredTypeIdentifiers) {
            UTType *t = [UTType typeWithIdentifier:candidate];
            if (t && ([t conformsToType:UTTypeMovie] ||
                      [t conformsToType:UTTypeVideo])) {
                typeID = candidate;
                break;
            }
        }
        if (!typeID &&
            [provider hasItemConformingToTypeIdentifier:UTTypeMovie.identifier])
            typeID = UTTypeMovie.identifier;
        if (!typeID) {
            finishOne(NO, [NSString stringWithFormat:@"类型不支持：%@",
                           [provider.registeredTypeIdentifiers
                               componentsJoinedByString:@", "]]);
            continue;
        }
        [provider loadFileRepresentationForTypeIdentifier:typeID
                                        completionHandler:^(NSURL *url, NSError *error) {
            if (!url) {
                finishOne(NO, error.localizedDescription);
                return;
            }
            // 回调里的临时文件回调结束即失效，必须当场拷贝
            NSURL *copied = [weakSelf copyIntoInbox:url];
            if (!copied) {
                finishOne(NO, @"拷贝到 App 失败");
                return;
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                WMVideoItem *item = [[WMVideoItem alloc] init];
                item.fileURL = copied;
                item.displayName = copied.lastPathComponent;
                [weakSelf.videos addObject:item];
            });
            finishOne(YES, nil);
        }];
    }
}

- (NSString *)displayNameForPHAsset:(PHAsset *)phAsset {
    for (PHAssetResource *res in [PHAssetResource assetResourcesForAsset:phAsset]) {
        if (res.originalFilename.length) return res.originalFilename;
    }
    return @"相册视频";
}

// 删除条目：文件来源删沙盒副本，相册资产只移除引用
- (void)deleteSandboxCopyOfItem:(WMVideoItem *)item {
    if (item.fileURL)
        [[NSFileManager defaultManager] removeItemAtURL:item.fileURL error:nil];
}

- (void)removeVideoAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.videos.count) return;
    [self deleteSandboxCopyOfItem:self.videos[index]];
    [self.videos removeObjectAtIndex:index];
    [self refreshBatchUI];
}

- (void)clearAllVideos {
    for (WMVideoItem *item in self.videos) [self deleteSandboxCopyOfItem:item];
    [self.videos removeAllObjects];
    [self refreshBatchUI];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller
    didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    if (self.pickingWatermark) {
        NSURL *url = urls.firstObject;
        if (!url) return;
        BOOL scoped = [url startAccessingSecurityScopedResource];
        NSData *data = [NSData dataWithContentsOfURL:url];
        UIImage *image = data ? [UIImage imageWithData:data] : nil;
        if (scoped) [url stopAccessingSecurityScopedResource];
        if (image) [self applyWatermarkImage:image name:url.lastPathComponent];
        return;
    }
    NSInteger failed = 0;
    for (NSURL *url in urls) {
        BOOL scoped = [url startAccessingSecurityScopedResource];
        NSURL *copied = [self copyIntoInbox:url];
        if (scoped) [url stopAccessingSecurityScopedResource];
        if (copied) {
            WMVideoItem *item = [[WMVideoItem alloc] init];
            item.fileURL = copied;
            item.displayName = url.lastPathComponent;
            [self.videos addObject:item];
        } else {
            failed++;
        }
    }
    [self refreshBatchUI];
    if (failed > 0)
        [self showAlert:[NSString stringWithFormat:
            @"%ld 个视频没导入成功（拷贝到 App 失败）。", (long)failed]];
}

#pragma mark - 网格

- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)s {
    return self.videos.count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)cv
                  cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    WMVideoCell *cell = [cv dequeueReusableCellWithReuseIdentifier:@"cell"
                                                      forIndexPath:indexPath];
    WMVideoItem *item = self.videos[indexPath.item];
    NSString *key = item.cacheKey;
    cell.thumbView.image = [self.thumbCache objectForKey:key];
    NSTimeInterval dur = item.duration > 0 ? item.duration
                                          : self.durationCache[key].doubleValue;
    cell.durationLabel.text = dur > 0
        ? [NSString stringWithFormat:@"%d:%02d", (int)dur / 60, (int)dur % 60]
        : @"";
    if (!cell.thumbView.image) {
        __weak typeof(self) weakSelf = self;
        if (item.assetIdentifier) {
            // 相册资产缩略图走 PHImageManager，不读原片文件
            PHAsset *phAsset = [PHAsset
                fetchAssetsWithLocalIdentifiers:@[item.assetIdentifier]
                                        options:nil].firstObject;
            if (phAsset) {
                PHImageRequestOptions *options = [[PHImageRequestOptions alloc] init];
                options.networkAccessAllowed = YES;
                options.deliveryMode = PHImageRequestOptionsDeliveryModeOpportunistic;
                [[PHImageManager defaultManager]
                    requestImageForAsset:phAsset
                              targetSize:CGSizeMake(300, 400)
                             contentMode:PHImageContentModeAspectFill
                                 options:options
                           resultHandler:^(UIImage *image, NSDictionary *info) {
                    if (!image) return;
                    dispatch_async(dispatch_get_main_queue(), ^{
                        [weakSelf.thumbCache setObject:image forKey:key];
                        if (indexPath.item < (NSInteger)weakSelf.videos.count &&
                            [weakSelf.videos[indexPath.item].cacheKey isEqualToString:key])
                            [weakSelf.grid reloadItemsAtIndexPaths:@[indexPath]];
                    });
                }];
            }
        } else if (item.fileURL) {
            NSURL *url = item.fileURL;
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
                NSTimeInterval d = CMTimeGetSeconds(asset.duration);
                AVAssetImageGenerator *gen =
                    [[AVAssetImageGenerator alloc] initWithAsset:asset];
                gen.appliesPreferredTrackTransform = YES;
                gen.maximumSize = CGSizeMake(300, 400);
                CGImageRef img = [gen copyCGImageAtTime:CMTimeMakeWithSeconds(0.1, 600)
                                             actualTime:nil error:nil];
                UIImage *thumb = img ? [UIImage imageWithCGImage:img] : nil;
                if (img) CGImageRelease(img);
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (thumb) [weakSelf.thumbCache setObject:thumb forKey:key];
                    if (d > 0 && isfinite(d)) weakSelf.durationCache[key] = @(d);
                    if (indexPath.item < (NSInteger)weakSelf.videos.count)
                        [weakSelf.grid reloadItemsAtIndexPaths:@[indexPath]];
                });
            });
        }
    }
    return cell;
}

- (UIContextMenuConfiguration *)collectionView:(UICollectionView *)cv
    contextMenuConfigurationForItemAtIndexPath:(NSIndexPath *)indexPath
                                         point:(CGPoint)point {
    __weak typeof(self) weakSelf = self;
    return [UIContextMenuConfiguration configurationWithIdentifier:nil
                                                   previewProvider:nil
                                                    actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggested) {
        UIAction *del = [UIAction actionWithTitle:@"删除"
                                            image:[UIImage systemImageNamed:@"trash"]
                                       identifier:nil
                                          handler:^(__kindof UIAction *a) {
            [weakSelf removeVideoAtIndex:indexPath.item];
        }];
        del.attributes = UIMenuElementAttributesDestructive;
        return [UIMenu menuWithTitle:@"" children:@[del]];
    }];
}

#pragma mark - 编辑 / 设置

- (void)openEditor {
    if (![WMTemplate hasWatermarkImage]) {
        [self pickWatermarkFromPhotos];
        return;
    }
    WMVideoItem *first = self.videos.firstObject;
    if (!first || first.fileURL) {
        [self presentEditorWithVideoURL:first.fileURL videoAsset:nil];
        return;
    }
    // 相册直读：先异步解析 AVAsset（iCloud 视频可能要下载）再进编辑页
    self.countLabel.text = @"正在打开预览…";
    __weak typeof(self) weakSelf = self;
    NSString *identifier = first.assetIdentifier;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *err = nil;
        AVAsset *asset = [WMExporter resolveAVAssetForAssetIdentifier:identifier
            downloadProgress:^(double fraction) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    weakSelf.countLabel.text = [NSString stringWithFormat:
                        @"正在从 iCloud 下载预览视频… %.0f%%", fraction * 100];
                });
            } error:&err];
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf refreshBatchUI];
            if (!asset) {
                [weakSelf showAlert:[NSString stringWithFormat:
                    @"预览打开失败：%@", err.localizedDescription ?: @"未知原因"]];
                return;
            }
            [weakSelf presentEditorWithVideoURL:nil videoAsset:asset];
        });
    });
}

- (void)presentEditorWithVideoURL:(NSURL *)videoURL videoAsset:(AVAsset *)videoAsset {
    __weak typeof(self) weakSelf = self;
    void (^onDone)(WMTemplate *) = ^(WMTemplate *saved) {
        weakSelf.template = saved;
        [weakSelf refreshBatchUI];
    };
    EditorViewController *editor = videoAsset
        ? [[EditorViewController alloc] initWithTemplate:self.template
                                              videoAsset:videoAsset
                                                  onDone:onDone]
        : [[EditorViewController alloc] initWithTemplate:self.template
                                                videoURL:videoURL
                                                  onDone:onDone];
    UINavigationController *nav = [[UINavigationController alloc]
        initWithRootViewController:editor];
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)openSettings {
    __weak typeof(self) weakSelf = self;
    WMSettingsViewController *settings = [[WMSettingsViewController alloc] init];
    settings.work = [self.template copy];
    settings.onDone = ^(WMTemplate *saved) {
        weakSelf.template = saved;
        [weakSelf refreshBatchUI];
    };
    UINavigationController *nav = [[UINavigationController alloc]
        initWithRootViewController:settings];
    if (nav.sheetPresentationController) {
        nav.sheetPresentationController.detents = @[
            [UISheetPresentationControllerDetent mediumDetent],
            [UISheetPresentationControllerDetent largeDetent],
        ];
        nav.sheetPresentationController.prefersGrabberVisible = YES;
    }
    [self presentViewController:nav animated:YES completion:nil];
}

#pragma mark - 批量处理

- (void)showProgressOverlay {
    self.progressOverlay = [[UIView alloc] initWithFrame:self.view.bounds];
    self.progressOverlay.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
    self.progressOverlay.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.progressOverlay];

    UIVisualEffectView *card = WMGlassView(24, NO);
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [self.progressOverlay addSubview:card];

    UILabel *title = [[UILabel alloc] init];
    title.text = @"处理中";
    title.font = [UIFont boldSystemFontOfSize:17];
    title.textColor = [UIColor labelColor];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    [card.contentView addSubview:title];

    self.batchLabel = [[UILabel alloc] init];
    self.batchLabel.font = [UIFont systemFontOfSize:14];
    self.batchLabel.textColor = [UIColor labelColor];
    self.batchLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [card.contentView addSubview:self.batchLabel];

    self.batchBar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    self.batchBar.translatesAutoresizingMaskIntoConstraints = NO;
    [card.contentView addSubview:self.batchBar];

    self.currentLabel = [[UILabel alloc] init];
    self.currentLabel.font = [UIFont systemFontOfSize:13];
    self.currentLabel.textColor = [UIColor secondaryLabelColor];
    self.currentLabel.numberOfLines = 1;
    self.currentLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    self.currentLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [card.contentView addSubview:self.currentLabel];

    self.currentBar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    self.currentBar.translatesAutoresizingMaskIntoConstraints = NO;
    [card.contentView addSubview:self.currentBar];

    __weak typeof(self) weakSelf = self;
    UIButton *cancel = [UIButton buttonWithType:UIButtonTypeSystem];
    [cancel setTitle:@"取消" forState:UIControlStateNormal];
    cancel.titleLabel.font = [UIFont boldSystemFontOfSize:16];
    [cancel setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
    cancel.translatesAutoresizingMaskIntoConstraints = NO;
    [cancel addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        weakSelf.batchCancelled = YES;
        weakSelf.currentJob.cancelled = YES;
    }] forControlEvents:UIControlEventTouchUpInside];
    [card.contentView addSubview:cancel];

    [NSLayoutConstraint activateConstraints:@[
        [card.centerXAnchor constraintEqualToAnchor:self.progressOverlay.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:self.progressOverlay.centerYAnchor],
        [card.leadingAnchor constraintEqualToAnchor:self.progressOverlay.leadingAnchor constant:28],
        [card.trailingAnchor constraintEqualToAnchor:self.progressOverlay.trailingAnchor constant:-28],

        [title.topAnchor constraintEqualToAnchor:card.contentView.topAnchor constant:20],
        [title.centerXAnchor constraintEqualToAnchor:card.contentView.centerXAnchor],
        [self.batchLabel.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:16],
        [self.batchLabel.leadingAnchor constraintEqualToAnchor:card.contentView.leadingAnchor constant:20],
        [self.batchLabel.trailingAnchor constraintEqualToAnchor:card.contentView.trailingAnchor constant:-20],
        [self.batchBar.topAnchor constraintEqualToAnchor:self.batchLabel.bottomAnchor constant:8],
        [self.batchBar.leadingAnchor constraintEqualToAnchor:self.batchLabel.leadingAnchor],
        [self.batchBar.trailingAnchor constraintEqualToAnchor:self.batchLabel.trailingAnchor],
        [self.currentLabel.topAnchor constraintEqualToAnchor:self.batchBar.bottomAnchor constant:16],
        [self.currentLabel.leadingAnchor constraintEqualToAnchor:self.batchLabel.leadingAnchor],
        [self.currentLabel.trailingAnchor constraintEqualToAnchor:self.batchLabel.trailingAnchor],
        [self.currentBar.topAnchor constraintEqualToAnchor:self.currentLabel.bottomAnchor constant:8],
        [self.currentBar.leadingAnchor constraintEqualToAnchor:self.batchLabel.leadingAnchor],
        [self.currentBar.trailingAnchor constraintEqualToAnchor:self.batchLabel.trailingAnchor],
        [cancel.topAnchor constraintEqualToAnchor:self.currentBar.bottomAnchor constant:18],
        [cancel.centerXAnchor constraintEqualToAnchor:card.contentView.centerXAnchor],
        [cancel.bottomAnchor constraintEqualToAnchor:card.contentView.bottomAnchor constant:-16],
    ]];
}

- (void)startBatch {
    if (self.videos.count == 0 || ![WMTemplate hasWatermarkImage]) return;
    CIImage *watermark = [CIImage imageWithContentsOfURL:
        [NSURL fileURLWithPath:[WMTemplate watermarkImagePath]]];
    if (!watermark) {
        [self showAlert:@"水印图读不出来，换一张 PNG 试试"];
        return;
    }
    NSArray<WMVideoItem *> *queue = [self.videos copy];
    WMTemplate *template = [self.template copy];
    self.batchCancelled = NO;
    [self showProgressOverlay];
    self.batchLabel.text = [NSString stringWithFormat:@"0 / %lu",
                            (unsigned long)queue.count];
    self.batchBar.progress = 0;
    self.currentBar.progress = 0;

    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSInteger okCount = 0;
        NSInteger savedToPhotos = 0;
        NSMutableArray<NSString *> *failures = [NSMutableArray array];
        NSString *outDir = [WMExporter outputDirectory];
        for (NSInteger i = 0; i < (NSInteger)queue.count; i++) {
            if (weakSelf.batchCancelled) break;
            WMVideoItem *item = queue[i];
            NSString *name = item.displayName ?: @"video.mp4";
            NSString *base = [name stringByDeletingPathExtension];
            // 去掉文件导入时加的时间戳前缀
            NSRange underscore = [base rangeOfString:@"_"];
            if (item.fileURL && underscore.location != NSNotFound &&
                underscore.location >= 10)
                base = [base substringFromIndex:underscore.location + 1];
            NSString *outName = [NSString stringWithFormat:@"%@_wm.mp4", base];
            NSString *outPath = [outDir stringByAppendingPathComponent:outName];
            NSInteger suffix = 2;
            while ([[NSFileManager defaultManager] fileExistsAtPath:outPath]) {
                outPath = [outDir stringByAppendingPathComponent:
                    [NSString stringWithFormat:@"%@_wm_%ld.mp4", base, (long)suffix++]];
            }
            WMExportJob *job = [[WMExportJob alloc] init];
            job.outputURL = [NSURL fileURLWithPath:outPath];
            weakSelf.currentJob = job;

            dispatch_async(dispatch_get_main_queue(), ^{
                weakSelf.batchLabel.text = [NSString stringWithFormat:@"%ld / %lu",
                    (long)i, (unsigned long)queue.count];
                weakSelf.batchBar.progress = (float)i / queue.count;
                weakSelf.currentLabel.text = name;
                weakSelf.currentBar.progress = 0;
            });

            // 来源解析：相册资产直读（iCloud 先下载），文件走沙盒副本
            NSError *err = nil;
            if (item.assetIdentifier) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    weakSelf.currentLabel.text = [NSString stringWithFormat:
                        @"%@ · 正在准备…", name];
                });
                AVAsset *asset = [WMExporter
                    resolveAVAssetForAssetIdentifier:item.assetIdentifier
                    downloadProgress:^(double fraction) {
                        dispatch_async(dispatch_get_main_queue(), ^{
                            weakSelf.currentLabel.text = [NSString stringWithFormat:
                                @"%@ · 正在从 iCloud 下载… %.0f%%",
                                name, fraction * 100];
                            weakSelf.currentBar.progress = fraction;
                        });
                    } error:&err];
                if (!asset) {
                    if (!weakSelf.batchCancelled)
                        [failures addObject:[NSString stringWithFormat:@"%@：%@",
                            name, err.localizedDescription ?: @"读取相册视频失败"]];
                    continue;
                }
                job.inputAsset = asset;
                if ([asset isKindOfClass:[AVURLAsset class]])
                    job.inputURL = ((AVURLAsset *)asset).URL;
                job.inputFileSize =
                    [WMExporter fileSizeForAssetIdentifier:item.assetIdentifier];
            } else {
                job.inputURL = item.fileURL;
            }

            BOOL ok = [WMExporter exportJob:job
                                   template:template
                              watermarkImage:watermark
                                   progress:^(double fraction) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    weakSelf.currentBar.progress = fraction;
                    weakSelf.batchBar.progress =
                        (i + fraction) / (double)queue.count;
                    weakSelf.currentLabel.text = [NSString stringWithFormat:@"%@ · %.0f%%",
                        name, fraction * 100];
                });
            } error:&err];

            if (ok && template.saveTarget == WMSaveTargetPhotos) {
                NSError *saveErr = nil;
                if ([WMExporter saveVideoToPhotos:job.outputURL error:&saveErr]) {
                    savedToPhotos++;
                    // 直接放相册：存入成功就删沙盒成品，不两边都留
                    [[NSFileManager defaultManager]
                        removeItemAtURL:job.outputURL error:nil];
                } else {
                    [failures addObject:[NSString stringWithFormat:@"%@：%@",
                        name, saveErr.localizedDescription]];
                }
            }
            if (ok) {
                okCount++;
            } else if (!weakSelf.batchCancelled) {
                [failures addObject:[NSString stringWithFormat:@"%@：%@",
                    name, err.localizedDescription ?: @"失败"]];
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf.progressOverlay removeFromSuperview];
            weakSelf.progressOverlay = nil;
            weakSelf.currentJob = nil;
            NSMutableString *msg = [NSMutableString stringWithFormat:@"成功 %ld 条",
                                    (long)okCount];
            if (weakSelf.batchCancelled) [msg appendString:@"（已取消，剩余未处理）"];
            if (failures.count) {
                [msg appendFormat:@"\n失败 %lu 条：\n%@",
                    (unsigned long)failures.count,
                    [failures componentsJoinedByString:@"\n"]];
            }
            if (savedToPhotos > 0)
                [msg appendFormat:@"\n已直接存入相册 %ld 条。", (long)savedToPhotos];
            if (template.saveTarget == WMSaveTargetFiles && okCount > 0)
                [msg appendString:@"\n成品在「文件 → 我的 iPhone → 批量水印 → Output」。"];
            else if (template.saveTarget == WMSaveTargetPhotos &&
                     okCount > savedToPhotos)
                [msg appendString:@"\n没存进相册的成品保留在「文件 → 我的 iPhone → 批量水印 → Output」。"];
            [weakSelf showAlert:msg];
        });
    });
}

- (void)showAlert:(NSString *)message {
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"批量水印" message:message
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好"
                                              style:UIAlertActionStyleDefault
                                            handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
