# 从 EasyApple 迁入记录

- 来源：`EasyIndie/EasyApple`，提交 `1189810`，路径 `apps/OrzMusic`。
- 落点：`OrzGeeker/OrzMusic`，路径 `clients/apple`。
- 迁移方式：单提交导入（`git archive` 只取 tracked 文件），不搬 Git 历史；
  EasyApple 侧历史仍公开可查。
- 迁移本身是 `refactor`，版本保持 `0.4.1`；第一次从本仓库正式发布从
  `apple-v0.5.0` 起。
- 迁移后必须用本目录的 `scripts/` 构建/测试/打包；设备/OCR 通用工具仍可
  从 [EasyApple](https://github.com/EasyIndie/EasyApple) 以绝对路径调用。
- 签名 profile 不入库；真机使用 Xcode Automatic Signing 生成的
  development/wildcard profile。
