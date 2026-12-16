//
//  FieldListView.swift
//  KIIKICK
//

import SwiftUI
import SwiftData

struct FieldListView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Field.name) private var fields: [Field]
    @State private var isPresentingRegistration = false
    @State private var selectedField: Field?
    @State private var isSynchronizing = false
    @State private var isDeletingField = false
    @State private var synchronizationError: String?
    @State private var deletionError: String?
    var onFieldPrepared: ((Field) -> Void)? = nil
    var onFieldSelected: ((Field) -> Void)? = nil

    var body: some View {
        let activeFields = fields.filter { !$0.isArchived }

        ScrollView {
            VStack(spacing: 16) {
                CtaView(
                    text: "새 경기장 등록하기",
                    type: .secondary,
                    size: .large,
                    isActive: !isDeletingField
                ) {
                    isPresentingRegistration = true
                }

                if isSynchronizing && activeFields.isEmpty {
                    ProgressView("경기장을 불러오는 중...")
                        .tint(.mint500)
                        .foregroundStyle(.gray300)
                        .padding(.top, 32)
                } else if let synchronizationError {
                    synchronizationErrorView(synchronizationError)
                }

                if activeFields.isEmpty && !isSynchronizing {
                    emptyState
                        .padding(.top, 48)
                } else {
                    LazyVStack(spacing: 16) {
                        ForEach(activeFields) { field in
                            fieldRow(field)
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        Task { await deleteField(field) }
                                    } label: {
                                        Label("삭제", systemImage: "trash")
                                    }
                                    .disabled(isDeletingField)
                                }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
        }
        .applyingSoftTopScrollEdgeEffect()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.gray950)
        .navigationBarHidden(true)
        .toolbar(.hidden, for: .tabBar)
        .safeAreaInset(edge: .top, spacing: 0) {
            header
        }
        .task { await synchronizeFields() }
        .refreshable { await synchronizeFields() }
        .alert("경기장을 삭제하지 못했어요", isPresented: Binding(
            get: { deletionError != nil }, set: { if !$0 { deletionError = nil } }
        )) { } message: { Text(deletionError ?? "") }
        .navigationDestination(item: $selectedField) { field in
            ReadyForMatchView(
                field: field,
                onPrepare: { onFieldPrepared?(field) },
                onDeleted: { selectedField = nil }
            )
        }
        .sheet(isPresented: $isPresentingRegistration) {
            NavigationStack {
                FieldCreationView(
                    onFinish: { isPresentingRegistration = false },
                    onFieldPrepared: { field in
                        isPresentingRegistration = false
                        onFieldPrepared?(field)
                    },
                    onFieldSaved: directFieldSaveHandler
                )
            }
        }
    }

    private func fieldRow(_ field: Field) -> some View {
        Button {
            if let onFieldSelected {
                onFieldSelected(field)
                dismiss()
            } else {
                selectedField = field
            }
        } label: {
            NaviRowView(text: field.name, textStyle: .title3M)
        }
        .buttonStyle(.plain)
        .disabled(isDeletingField)
    }

    private var directFieldSaveHandler: ((Field) -> Void)? {
        guard let onFieldSelected else { return nil }
        return { field in
            isPresentingRegistration = false
            onFieldSelected(field)
        }
    }

    private func synchronizationErrorView(_ message: String) -> some View {
        VStack(spacing: 12) {
            Text(message)
                .font(.body4R)
                .foregroundStyle(.gray300)
                .multilineTextAlignment(.center)
            Button("다시 불러오기") { Task { await synchronizeFields() } }
                .font(.label4SB)
                .foregroundStyle(.mint500)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Text("아직 등록한 경기장이 없어요")
                .font(.title4SB)
            Text("내 움직임을 경기장에 정확히 표시하려면\n경기장 등록이 필요해요")
                .font(.body4R)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.gray50)
        .frame(maxWidth: .infinity)
    }

    private var header: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.backward")
                    .foregroundStyle(.gray50)
                    .frame(width: 44, height: 44)
                    .glassCircleBackground()
            }
            .buttonStyle(.plain)

            Spacer()

            Text("내 경기장")
                .font(.head3B)
                .foregroundStyle(.colorTextPrimary)

            Spacer()

            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .background(Color.gray950)
    }

    private func synchronizeFields() async {
        guard UserSession.token != nil, !isSynchronizing else { return }
        isSynchronizing = true
        synchronizationError = nil
        defer { isSynchronizing = false }
        do {
            try await VenueStore.synchronize(context: modelContext)
        } catch {
            guard !Task.isCancelled else { return }
            synchronizationError = "경기장 목록을 동기화하지 못했어요.\n로컬 경기장은 그대로 사용할 수 있어요."
        }
    }

    private func deleteField(_ field: Field) async {
        guard !isDeletingField else { return }
        isDeletingField = true
        defer { isDeletingField = false }

        do {
            try await VenueStore.archive(
                field,
                idempotencyKey: UUID(),
                context: modelContext
            )
        } catch {
            guard !Task.isCancelled else { return }
            if case let NetworkError.invalidHttpStatusCode(_, message) = error {
                deletionError = message ?? "경기장을 삭제하지 못했어요. 다시 시도해 주세요"
            } else {
                deletionError = "경기장을 삭제하지 못했어요. 다시 시도해 주세요"
            }
        }
    }
}

private extension View {
    @ViewBuilder
    func applyingSoftTopScrollEdgeEffect() -> some View {
        if #available(iOS 26.0, *) {
            scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            self
        }
    }
}

#Preview("목록 있음") {
    NavigationStack {
        FieldListView(onFieldPrepared: { _ in })
    }
}
