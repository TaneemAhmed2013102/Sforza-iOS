//
//  BoardActions.swift
//  Sforza
//
//  Changes to the board that touch several models at once: moving cards, adding and deleting columns.
//

import Foundation
import SwiftData

@MainActor
enum BoardActions {
    /// An order that puts a card at the top of a column.
    static func topOrder(in key: String, among applications: [JobApplication]) -> Double {
        (applications.filter { $0.stage == key }.map(\.order).min() ?? 1) - 1
    }

    /// Moves a card into a column, at the top or just before another card.
    static func move(_ application: JobApplication, to key: String, before target: JobApplication? = nil, among applications: [JobApplication]) {
        guard application != target else { return }
        let column = applications.filter { $0.stage == key && $0 != application }.sorted { $0.order < $1.order }
        if let target, let index = column.firstIndex(of: target) {
            let previous = index > 0 ? column[index - 1].order : target.order - 2
            application.move(to: key, order: (previous + target.order) / 2)
        } else {
            application.move(to: key, order: topOrder(in: key, among: applications))
        }
    }

    /// Adds a column after another one; it shares the meaning of the stage it follows.
    static func addColumn(_ label: String, after column: BoardColumn, columns: [BoardColumn], context: ModelContext) {
        let new = BoardColumn(key: column.base.newColumnKey(), label: label, position: column.position + 1)
        for other in columns where other.position > column.position {
            other.position += 1
        }
        context.insert(new)
    }

    /// Brings back a built-in stage that was deleted, at its usual place.
    static func restore(_ stage: BuiltinStage, columns: [BoardColumn], context: ModelContext) {
        let order = BuiltinStage.allCases
        let stageIndex = order.firstIndex(of: stage) ?? 0
        // After the last column whose stage comes before this one.
        let position = (columns.last { (order.firstIndex(of: $0.base) ?? 0) < stageIndex }?.position ?? -1) + 1
        for other in columns where other.position >= position {
            other.position += 1
        }
        context.insert(BoardColumn(key: stage.rawValue, label: stage.label, position: position))
    }

    /// Deletes a column and sends its cards to another one. The last column always stays.
    static func delete(_ column: BoardColumn, moveTo target: BoardColumn, columns: [BoardColumn], applications: [JobApplication], context: ModelContext) {
        guard columns.count > 1, column != target else { return }
        for application in applications where application.stage == column.key {
            application.move(to: target.key, order: topOrder(in: target.key, among: applications))
        }
        context.delete(column)
        for (index, other) in columns.filter({ $0 != column }).sorted(by: { $0.position < $1.position }).enumerated() {
            other.position = index
        }
    }
}
