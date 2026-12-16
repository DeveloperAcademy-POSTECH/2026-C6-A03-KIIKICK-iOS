//
//  AnalyzingView.swift
//  KIIKICK
//
//  Figma node 585:6808 "analyzing" (이슈 #43) — 경기 분석 중 보여주는 로딩 화면.
//  "JSON 파일 재생은 Lottie로 재생" 요구사항대로 LottieView(Components/LottieView.swift)
//  + KIIKICK Global/Animations/analyzing.json을 쓴다.
//
//  이슈 #107: "분석 보기"를 누르면 Figma에 없는 버튼 로딩 상태 없이 곧바로 이 화면이 떠야
//  한다. 네비게이션 스택에 push하는 대신 ReadyForDetailView가 .fullScreenCover로 띄운다 —
//  push 방식은 끝날 때 "ready+analyzing 두 단계를 detail로 교체"하는 NavigationPath
//  조작이 필요했는데, 그 과정에서 화면이 한 번 더 그려지는 문제가 있었다. 뜨는 즉시
//  운동장 업로드·workout-submissions 제출(WorkoutSubmissionService)을 수행하고, 끝나면
//  스스로 닫히면서 결과(onFinished)를 ReadyForDetailView에 돌려준다 — 이후 네비게이션
//  처리(성공 시 detail로 교체, 실패 시 에러 알림)는 거기서 한다.
//

import SwiftUI
import SwiftData

struct AnalyzingView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let entry: AnalysisEntry
    var onFinished: (Result<AnalysisEntry, Error>) -> Void

    var body: some View {
        VStack(spacing: 32) {
            Text("경기를 분석 중이에요")
                .font(.head3B)
                .foregroundStyle(.colorTextPrimary)

            // analyzing.json의 원본 캔버스는 402×312(공이 거의 전체 폭을 가로질러
            // 튀어다니는 애니메이션)이라, 정사각형 프레임으로 찌그러뜨리지 않게
            // 같은 비율(402:312)을 유지해서 키운다.
            LottieView(name: "analyzing")
                .frame(width: 300, height: 300 * 312 / 402)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.gray950)
        .task {
            do {
                try await WorkoutSubmissionService.submit(records: entry.records, modelContext: modelContext)
                for record in entry.records { record.hasViewedAnalysis = true }
                try modelContext.save()
                dismiss()
                onFinished(.success(entry))
            } catch {
                dismiss()
                onFinished(.failure(error))
            }
        }
    }
}

#if DEBUG
#Preview {
    AnalyzingView(entry: .previewSample) { _ in }
}
#endif
