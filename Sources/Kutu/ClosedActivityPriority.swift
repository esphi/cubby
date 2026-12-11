extension NotchController {
    nonisolated static func closedActivity(isActive: (Activity) -> Bool) -> Activity {
        // Claude/Codex çalışırken çentikte o kalır; müzik yalnız kenar çizgisiyle görünür (Emre, 11 Ara).
        let priority: [Activity] = [
            .offline, .meeting, .agentDone, .charging, .match, .focus,
            .lowBattery, .download, .agentWorking, .music, .timer,
        ]
        return priority.first(where: isActive) ?? .none
    }
}
