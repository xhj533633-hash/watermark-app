# 批量水印 BatchWatermark

原生 iOS App：批量给视频加图片水印。选视频（相册/文件多选）→ 编辑水印
（拖动摆位、混合模式默认叠加、大小/不透明度、时间段三模式）→ 整批导出
（HEVC/H.264、体积封顶、存相册/文件、真实进度、可取消）。

- Bundle ID: com.jack.batchwatermark（定死，改了等于换 App）
- 构建：GitHub Actions macos-latest 跑 `bash build.sh`，产物
  `BatchWatermark-unsigned.ipa`（未签名，自签安装）
- 源码：Objective-C + UIKit，无第三方依赖

<!-- retrigger build 2026-12-30 -->
