import SwiftUI
import SwiftData
import PhotosUI

extension BookDetailView {

    var leadingToolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            HStack(spacing: 8) {
                backButton
                sidebarToggleButton
            }
        }
    }

    private var backButton: some View {
        Button {
            onBack?()
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.primary)
        }
    }

    private var sidebarToggleButton: some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                isSidebarVisible.toggle()
            }
        } label: {
            Image(systemName: isSidebarVisible ? "sidebar.left" : "sidebar.right")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)
        }
    }

    var trailingToolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            HStack(spacing: 8) {
                gridModeMenu
                editToggleButton
                moreOptionsMenu
            }
        }
    }

    private var gridModeMenu: some View {
        Menu {
            Picker("视图布局".appLocalized, selection: $gridModeValue) {
                ForEach(GridMode.allCases, id: \.rawValue) { mode in
                    Label(mode.displayName, systemImage: mode.iconName)
                        .tag(mode.rawValue)
                }
            }
        } label: {
            Image(systemName: gridMode.iconName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)
        }
    }

    private var editToggleButton: some View {
        Button {
            withAnimation {
                isEditing.toggle()
            }
        } label: {
            if isEditing {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.pink)
            } else {
                Image(systemName: "list.number")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.primary)
            }
        }
    }

    private var moreOptionsMenu: some View {
        Group {
            Menu {
                addPageMenu

                Button {
                    showingCoverPicker = true
                } label: {
                    Label("修改封面".appLocalized, systemImage: "photo")
                }

                Button {
                    showingRenameBookAlert = true
                } label: {
                    Label("重命名手帐".appLocalized, systemImage: "pencil")
                }

                Divider()

                Button {
                    isBatchEditing = true
                    selectedPages.removeAll()
                } label: {
                    Label("批量编辑".appLocalized, systemImage: "checkmark.circle")
                }

                Divider()

                Button {
                    showingTrash = true
                } label: {
                    Label("垃圾篓".appLocalized, systemImage: "trash")
                }

                Divider()

                Button {
                    showingBatchConfirmation = true
                } label: {
                    Label("批量处理小裙装".appLocalized, systemImage: "wand.and.stars")
                }

                Button {
                    showingRepairConfirmation = true
                } label: {
                    Label("修复数据".appLocalized, systemImage: "hammer")
                }

                Button {
                    showingBatchReplaceSheet = true
                } label: {
                    Label("一键替换主图".appLocalized, systemImage: "arrow.triangle.2.circlepath")
                }
            } label: {
                moreMenuIcon
            }
            .simultaneousGesture(
                TapGesture().onEnded {
                }
            )
        }
    }

    private var addPageMenu: some View {
        Menu {
            Button {
                showingNewPageBackgroundSheet = true
            } label: {
                Label("选择底图新建".appLocalized, systemImage: "square.on.square")
            }

            Divider()

            Button {
                showingBatchPhotoPicker = true
            } label: {
                Label("批量添加图片书页".appLocalized, systemImage: "photo.stack")
            }
        } label: {
            Label("新增书页".appLocalized, systemImage: "doc.badge.plus")
        }
    }

    private var moreMenuIcon: some View {
        Image(systemName: "ellipsis.circle")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.primary)
    }



}
