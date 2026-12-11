import SwiftUI

extension Focus {
    func start(todo: Agenda.Todo) {
        guard todo.timing.annualYear == nil else { return }
        start(minutes: lastWorkMinutes, todo: todo)
    }

    func completeTodo(in agenda: Agenda) {
        guard let todo = finishedTodo else { return }
        agenda.complete(todo)
        stop()
    }
}

extension NotchController {
    func focusOn(_ todo: Agenda.Todo) {
        focus.start(todo: todo)
        tab = .odak
    }
}
