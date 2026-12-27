import Foundation

@MainActor
final class StreamStore {

    private struct Buffer {

        var nextSequence = 0

        var pending: [Int: StreamContent] = [:]

        var text = ""

        var dirty = false

        var finished = false
    }

    private var buffers: [String: Buffer] = [:]

    private var flushTask: Task<Void, Never>?

    var onRender: (@MainActor (String, String) -> Void)?

    var onGap: (@MainActor (String) -> Void)?

    func receive(
        id: String,
        sequence: Int,
        content: StreamContent,
        initialText: String = ""
    ) {

        var buffer = buffers[id] ?? Buffer(
            text: initialText
        )

        guard !buffer.finished else {
            return
        }

        guard sequence >= buffer.nextSequence else {
            return
        }

        guard buffer.pending[sequence] == nil else {
            return
        }

        buffer.pending[sequence] = content

        while let part = buffer.pending.removeValue(
            forKey: buffer.nextSequence
        ) {

            switch part {

            case .delta(let value):

                buffer.text.append(value)

            case .snapshot(let value):

                buffer.text = value
            }

            buffer.nextSequence += 1

            buffer.dirty = true
        }

        buffers[id] = buffer

        scheduleFlush()
    }

    private func scheduleFlush() {

        guard flushTask == nil else {
            return
        }

        flushTask = Task { [weak self] in

            try? await Task.sleep(
                nanoseconds: 33_000_000
            )

            guard !Task.isCancelled else {
                return
            }

            self?.flush()
        }
    }

    private func flush() {

        flushTask = nil

        for id in Array(buffers.keys) {

            guard var buffer = buffers[id],
                  buffer.dirty else {
                continue
            }

            buffer.dirty = false

            buffers[id] = buffer

            onRender?(id, buffer.text)
        }
    }

    func finish(
        id: String,
        finalText: String?
    ) {

        guard var buffer = buffers[id] else {

            if let finalText {
                onRender?(id, finalText)
            }

            return
        }

        if let finalText {

            buffer.text = finalText

            buffer.pending.removeAll()

        } else if !buffer.pending.isEmpty {

            onGap?(id)

            return
        }

        buffer.finished = true

        buffer.dirty = false

        buffers[id] = buffer

        onRender?(id, buffer.text)
    }

    func reset() {

        flushTask?.cancel()

        flushTask = nil

        buffers.removeAll()
    }
}
