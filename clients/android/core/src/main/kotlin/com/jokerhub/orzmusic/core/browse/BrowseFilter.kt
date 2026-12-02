package com.jokerhub.orzmusic.core.browse

/**
 * 浏览筛选：**格式与分组二选一，格式优先**。
 *
 * 「分组」不是服务端字段，而是格式的集合（模块音乐 = xm/mod/it/…），
 * 所以两个条件不能同时发出去 —— 服务端只会按 `format` 优先处理，
 * 客户端却以为自己在按分组筛，出问题时最难查。
 *
 * 与 Apple 端 `OrzMusicCore/BrowseFilter.swift` 同一套语义。
 *
 * @property format 单个格式（xm / mp3 …），最具体。
 * @property group  浏览分组（modules / retro / synth / standard）。
 */
data class BrowseFilter(
    val format: String? = null,
    val group: String? = null,
) {
    /** 发给服务端的 `format` 参数。 */
    val queryFormat: String? get() = format

    /** 发给服务端的 `group` 参数 —— 只在没有具体格式时才有意义。 */
    val queryGroup: String? get() = if (format == null) group else null

    /** 是否处于任何筛选状态（区别于「全部曲目」）。 */
    val isFiltering: Boolean get() = format != null || group != null

    companion object {
        /** 选中某个格式：分组让位，二者互斥。 */
        fun ofFormat(format: String?): BrowseFilter = BrowseFilter(format = format)

        /** 选中某个分组：清掉具体格式。 */
        fun ofGroup(group: String?): BrowseFilter = BrowseFilter(group = group)
    }
}
