package com.jokerhub.orzmusic.android.ui.screens

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.tv.material3.Button
import androidx.tv.material3.Text
import com.jokerhub.orzmusic.core.model.FormatCount
import com.jokerhub.orzmusic.core.model.Song
import com.jokerhub.orzmusic.android.ui.EmptyPane
import com.jokerhub.orzmusic.android.ui.FormatChip
import com.jokerhub.orzmusic.android.ui.OrzButton
import com.jokerhub.orzmusic.android.ui.FormatCatalog
import com.jokerhub.orzmusic.android.ui.OrzColors
import com.jokerhub.orzmusic.android.ui.orzButtonColors
import com.jokerhub.orzmusic.android.ui.SongRow
import com.jokerhub.orzmusic.android.ui.SongTableHeader

/**
 * 曲库主视图 —— 对齐 Web 端 `song-table`。
 *
 * 宽屏显示「标题 / 艺术家 / 专辑 / 格式 / 大小 / 时长」；
 * 手机只保留最有用的列。格式分组在宽屏由左侧栏承担，窄屏才用横向 chips。
 *
 * 刻意保持无状态：截图测试直接喂数据，不碰网络/ViewModel。
 */
@Composable
fun LibraryContent(
    songs: List<Song>,
    formats: List<FormatCount>,
    selectedFormat: String?,
    selectedGroup: String? = null,
    totalSongs: Int,
    totalArtists: Int,
    loading: Boolean,
    isSearching: Boolean,
    searchQuery: String,
    currentId: String?,
    isPlaying: Boolean,
    locatedSongId: String?,
    onFormat: (String?) -> Unit,
    onGroup: (String?) -> Unit = {},
    onSong: (Song, List<Song>) -> Unit,
    onLoadMore: () -> Unit,
    onClearSearch: () -> Unit,
    shellWide: Boolean? = null,
    /// 窗口宽度（含侧栏）。列降级要用它判断：Web 的 `@media(max-width:1000px)`
    /// 量的是 viewport，而 `maxWidth` 这里是侧栏之后的内容宽，直接用会早一档。
    shellWidth: Dp? = null,
    modifier: Modifier = Modifier
) {
    BoxWithConstraints(modifier = modifier.fillMaxSize()) {
        // 内容区自己也要判断：侧栏占掉 236dp 后，屏幕宽 ≠ 可用宽。
        val table = maxWidth >= 560.dp
        val wideShell = shellWide ?: (maxWidth >= 760.dp)
        // 列降级口径三端统一：窗口 ≥1000 才显示专辑/大小（Web `@media(max-width:1000px)`）。
        val tierWidth = shellWidth ?: maxWidth
        val showAlbum = tierWidth >= 1000.dp
        val showSize = tierWidth >= 1000.dp
        val pagePadding = if (table) 22.dp else 12.dp
        val listState = rememberLazyListState()

        // 滚到接近底部自动加载下一页（与 Web `onScroll` 的 240px 阈值、Apple
        // `onScrollGeometryChange` 同一策略）。底部「加载更多」按钮保留作兜底。
        val nearBottom by remember {
            derivedStateOf {
                val layout = listState.layoutInfo
                val lastVisible = layout.visibleItemsInfo.lastOrNull()?.index ?: return@derivedStateOf false
                lastVisible >= layout.totalItemsCount - 4
            }
        }
        LaunchedEffect(nearBottom, songs.size, totalSongs) {
            if (nearBottom && !isSearching && !loading && songs.size < totalSongs) {
                onLoadMore()
            }
        }
        val groups = remember(formats) { FormatCatalog.groups(formats) }

        LaunchedEffect(locatedSongId) {
            val id = locatedSongId ?: return@LaunchedEffect
            val index = songs.indexOfFirst { it.id == id }
            if (index >= 0) listState.animateScrollToItem(index)
        }

        Column(modifier = Modifier.fillMaxSize()) {
            Column(modifier = Modifier.padding(horizontal = pagePadding, vertical = 8.dp)) {
                if (!wideShell) {
                    Text(
                        text = if (isSearching) {
                            "搜索结果"
                        } else {
                            selectedFormat?.uppercase()
                                ?: selectedGroup?.let { FormatCatalog.groupLabel(it) }
                                ?: "全部曲目"
                        },
                        color = OrzColors.Text,
                        fontSize = 20.sp,
                        fontWeight = FontWeight.Bold
                    )
                }
                Text(
                    text = if (isSearching) {
                        "“$searchQuery” · ${songs.size} 个结果"
                    } else {
                        "$totalSongs 首 · $totalArtists 位艺术家 · ${formats.size} 种格式"
                    },
                    color = OrzColors.Muted,
                    fontSize = 12.sp
                )
            }

            // 手机/平板紧凑布局：格式分组用横向 chips；有侧栏时由侧栏承担。
            if (!wideShell) {
                LazyRow(
                    modifier = Modifier.fillMaxWidth(),
                    contentPadding = PaddingValues(horizontal = pagePadding),
                    horizontalArrangement = Arrangement.spacedBy(7.dp)
                ) {
                    item {
                        FormatChip(
                            label = "全部",
                            count = totalSongs.takeIf { it > 0 },
                            selected = selectedFormat == null && selectedGroup == null,
                            onClick = {
                                onFormat(null)
                                onGroup(null)
                            }
                        )
                    }
                    // 分组（模块音乐 / 复古主机 / 芯片与合成）与格式同在这一行：
                    // 手机没有侧栏，分组筛选也得能用（Apple 端是抽屉，这里是同一条 chip 行）。
                    items(groups, key = { "g-" + it.id }) { group ->
                        FormatChip(
                            label = group.label,
                            count = group.count.takeIf { it > 0 },
                            selected = selectedGroup == group.id && selectedFormat == null,
                            onClick = {
                                val wholeGroup = selectedGroup == group.id && selectedFormat == null
                                onGroup(if (wholeGroup) null else group.id)
                            }
                        )
                    }
                    items(formats, key = { it.format }) { item ->
                        FormatChip(
                            label = item.format,
                            count = item.count,
                            selected = selectedFormat == item.format,
                            onClick = { onFormat(item.format) }
                        )
                    }
                }
            }

            Spacer(Modifier.height(8.dp))
            when {
                loading && songs.isEmpty() -> EmptyPane("正在整理音乐资料库…", Modifier.padding(top = 40.dp))
                songs.isEmpty() -> EmptyPane(
                    if (isSearching) "没有找到曲目，换个关键词试试" else "这个筛选下还没有曲目",
                    Modifier.padding(top = 40.dp)
                )
                else -> LazyColumn(
                    modifier = Modifier.fillMaxWidth().weight(1f),
                    state = listState,
                    contentPadding = PaddingValues(horizontal = pagePadding, vertical = 2.dp),
                    verticalArrangement = Arrangement.spacedBy(2.dp)
                ) {
                    if (table) {
                        item {
                            SongTableHeader(showAlbum = showAlbum, showSize = showSize)
                        }
                    }
                    items(songs, key = { it.id }) { song ->
                        SongRow(
                            song = song,
                            isCurrent = currentId == song.id,
                            isPlaying = isPlaying && currentId == song.id,
                            onClick = { onSong(song, songs) },
                            showArtist = table,
                            showAlbum = showAlbum,
                            showSize = showSize
                        )
                    }
                    if (!isSearching && songs.size < totalSongs) {
                        item {
                            Row(
                                modifier = Modifier.fillMaxWidth().padding(vertical = 12.dp),
                                horizontalArrangement = Arrangement.Center
                            ) {
                                OrzButton(onClick = onLoadMore) {
                                    Text(if (loading) "加载中…" else "加载更多 · ${songs.size}/$totalSongs")
                                }
                            }
                        }
                    }
                }
            }

            if (isSearching) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(horizontal = pagePadding, vertical = 6.dp),
                    horizontalArrangement = Arrangement.Center
                ) {
                    OrzButton(onClick = onClearSearch) { Text("清除搜索") }
                }
            }
        }
    }
}
