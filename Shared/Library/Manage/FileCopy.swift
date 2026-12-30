import Foundation

nonisolated enum FileCopy {
    /// 同步拷贝会阻塞调用线程。中断后由调用方清理残留文件。
    /// 同卷克隆不触发进度回调，调用方要在拷贝结束后再次检查取消状态。
    static func copy(
        _ source: URL, to target: URL, flags: Int32 = COPYFILE_CLONE, progress: (Int64) -> Void
    ) throws {
        guard let state = copyfile_state_alloc() else { throw POSIXError(.ENOMEM) }
        defer { copyfile_state_free(state) }
        let callback: copyfile_callback_t = { what, stage, state, _, _, context in
            if what == COPYFILE_COPY_DATA, let context {
                let context = context.assumingMemoryBound(to: Context.self)
                if stage == COPYFILE_ERR {
                    // `CONTINUE` 会反复重写失败的数据块。先保存 errno，`QUIT` 后它可能改变。
                    context.pointee.code = errno
                    return COPYFILE_QUIT
                }
                if stage == COPYFILE_PROGRESS {
                    var copied: off_t = 0
                    copyfile_state_get(state, UInt32(COPYFILE_STATE_COPIED), &copied)
                    context.pointee.progress(Int64(copied))
                }
            }
            // `copyfile` 同步执行回调，`Task.isCancelled` 仍指向发起拷贝的任务。
            return Task.isCancelled ? COPYFILE_QUIT : COPYFILE_CONTINUE
        }
        let (result, code) = withoutActuallyEscaping(progress) { progress in
            var context = Context(progress: progress)
            return withUnsafeMutablePointer(to: &context) { pointer in
                copyfile_state_set(
                    state, UInt32(COPYFILE_STATE_STATUS_CB), unsafeBitCast(callback, to: UnsafeRawPointer.self))
                copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CTX), pointer)
                // `COPYFILE_CLONE` 隐含 `COPYFILE_EXCL`，克隆失败时改用普通拷贝。
                let result = copyfile(
                    source.path(percentEncoded: false), target.path(percentEncoded: false), state,
                    copyfile_flags_t(flags))
                return (result, pointer.pointee.code ?? errno)
            }
        }
        guard result != 0 else { return }
        if Task.isCancelled { throw CancellationError() }
        throw error(code, source: source)
    }

    static func error(_ code: Int32, source: URL) -> any Error {
        let path = [NSFilePathErrorKey: source.path(percentEncoded: false)]
        switch code {
        case ENOSPC: return CocoaError(.fileWriteOutOfSpace, userInfo: path)
        case ENOENT: return CocoaError(.fileReadNoSuchFile, userInfo: path)
        default: return POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
    }

    private struct Context {
        let progress: (Int64) -> Void
        var code: Int32?
    }
}
