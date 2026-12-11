import Foundation

/// 带进度和取消的单文件拷贝，基于 copyfile(3)。同卷时 clone，瞬间完成、不占额外空间，期间没有进度回调；
/// 跨卷（U 盘、第三方文件提供方）时按块拷贝，每块回调一次已拷字节数。
enum FileCopy {
    /// 目标已存在时失败，不覆盖。当前 Task 被取消时在下一块中止并抛 `CancellationError`；写入出错时立即中止并抛出对应错误。
    /// 中止时写了一半的目标文件会留在原地，由调用方清理（`LibraryFiles.importFiles` 删掉整个暂存目录）。
    /// clone 不经过回调，取消要由调用方在拷贝之后再查一次。同步阻塞，不要在主线程调用。
    /// `flags` 只给测试用，去掉 `COPYFILE_CLONE` 才能在同一个卷上走到按块拷贝。
    static func copy(
        _ source: URL, to target: URL, flags: Int32 = COPYFILE_CLONE, progress: (Int64) -> Void
    ) throws {
        guard let state = copyfile_state_alloc() else { throw POSIXError(.ENOMEM) }
        defer { copyfile_state_free(state) }
        let callback: copyfile_callback_t = { what, stage, state, _, _, context in
            if what == COPYFILE_COPY_DATA, let context {
                let context = context.assumingMemoryBound(to: Context.self)
                if stage == COPYFILE_ERR {
                    // 数据回调遇到写入错误时返回 CONTINUE 会重写同一块，磁盘写满时永远写不完。
                    // errno 先存下来，因为 QUIT 之后 copyfile 不保证还留着它。
                    context.pointee.code = errno
                    return COPYFILE_QUIT
                }
                if stage == COPYFILE_PROGRESS {
                    var copied: off_t = 0
                    copyfile_state_get(state, UInt32(COPYFILE_STATE_COPIED), &copied)
                    context.pointee.progress(Int64(copied))
                }
            }
            // 回调在调用 copyfile 的线程上同步执行，读到的是发起拷贝的那个 Task 的取消状态。
            return Task.isCancelled ? COPYFILE_QUIT : COPYFILE_CONTINUE
        }
        let (result, code) = withoutActuallyEscaping(progress) { progress in
            var context = Context(progress: progress)
            return withUnsafeMutablePointer(to: &context) { pointer in
                copyfile_state_set(
                    state, UInt32(COPYFILE_STATE_STATUS_CB), unsafeBitCast(callback, to: UnsafeRawPointer.self))
                copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CTX), pointer)
                // COPYFILE_CLONE 先试 clone，不行退回普通拷贝，并且隐含 COPYFILE_EXCL。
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

    /// copyfile 失败时的 errno 换成要抛的错误。常见的两种换成 CocoaError，提示文案和 FileManager.copyItem 抛的一样带文件名。
    static func error(_ code: Int32, source: URL) -> any Error {
        let path = [NSFilePathErrorKey: source.path(percentEncoded: false)]
        switch code {
        case ENOSPC: return CocoaError(.fileWriteOutOfSpace, userInfo: path)
        case ENOENT: return CocoaError(.fileReadNoSuchFile, userInfo: path)
        default: return POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
    }

    /// 经 `COPYFILE_STATE_STATUS_CTX` 交给回调的数据。
    private struct Context {
        let progress: (Int64) -> Void
        /// 数据回调报告写入错误时的 errno。
        var code: Int32?
    }
}
