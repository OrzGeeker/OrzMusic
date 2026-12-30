import Fluent
import Vapor

func routes(_ app: Application) throws {
    // 前端页面
    try app.register(collection: FrontendController())
    // 外链分享页 / 嵌入页（issue #19）
    try app.register(collection: ShareController())
    // 许可与源码 / 隐私政策（WEB-02 / WEB-03）
    try app.register(collection: LegalController())
    // robots.txt / sitemap.xml（WEB-09）
    try app.register(collection: SeoController())

    // API
    try app.register(collection: SongController())
    try app.register(collection: ArtistController())
    try app.register(collection: AlbumController())
    try app.register(collection: PlaylistController(adminAPIToken: app.adminAPIToken))
    try app.register(collection: ScannerController(
        adminAPIToken: app.adminAPIToken,
        scanRoot: app.scanRoot
    ))
    try app.register(collection: UploadController(adminAPIToken: app.adminAPIToken))
    try app.register(collection: SystemController())
    try app.register(collection: PlaybackDiagnosticsController())
}
