enum AnalysisRoute: Hashable {
    case ready(AnalysisEntry)
    case detail(AnalysisEntry, showComments: Bool = false)
}
