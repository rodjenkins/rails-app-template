# frozen_string_literal: true

require 'fileutils'

module NewApp
  # Writes the reviewed changes. If any write fails, or the operator hits
  # Ctrl-C, it undoes every earlier write, newest first, so no half-renamed
  # app and no marker is left behind.
  class Apply
    def initialize(root:)
      @root = root
    end

    def call(operations)
      undo = []
      operations.each { |operation| perform(operation, undo) }
    rescue StandardError, Interrupt => e
      undo.reverse_each(&:call)
      raise WriteFailed, "#{e.message}. Restored the working tree; nothing was changed."
    end

    private

    attr_reader :root

    def perform(operation, undo)
      case operation
      when Edit then edit(operation.path, operation.before, operation.after, undo)
      when Create then create(operation.path, operation.content, operation.mode, undo)
      when Rename then rename(operation, undo)
      end
    end

    def edit(path, before, after, undo)
      full = unchanged(path, before)
      undo << restore(full, before, File.stat(full).mode)
      File.write(full, after)
    end

    def rename(operation, undo)
      full = unchanged(operation.from, operation.before)
      mode = File.stat(full).mode
      create(operation.to, operation.after, mode & 0o777, undo)
      undo << restore(full, operation.before, mode)
      File.delete(full)
    end

    def create(path, content, mode, undo)
      full = File.join(root, path)
      make_parents(File.dirname(full), undo)
      File.open(full, File::WRONLY | File::CREAT | File::EXCL, mode) do |file|
        undo << -> { File.delete(full) }
        file.write(content)
      end
      File.chmod(mode, full)
    end

    def make_parents(dir, undo)
      return if File.directory?(dir)

      make_parents(File.dirname(dir), undo)
      Dir.mkdir(dir)
      undo << -> { Dir.rmdir(dir) }
    end

    def unchanged(path, before)
      full = File.join(root, path)
      raise WriteFailed, "#{path} changed after the review" unless File.file?(full) && File.read(full) == before

      full
    end

    def restore(full, content, mode)
      lambda do
        File.write(full, content)
        File.chmod(mode, full)
      end
    end
  end
end
