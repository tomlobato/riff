# frozen_string_literal: true

module Riff
  module Util
    module_function

    # Resolves `nodes` (Symbols, Strings with or without "::", Modules) node by node from Object and
    # answers nil only when a node is not defined, or is not a valid constant name (resource and action
    # names come from the URL). An error raised while loading the file of a defined node (the autoload
    # Zeitwerk registers) propagates, NoMethodError included: a broken Validator, Authorize or Action is
    # a 500, not a "class does not exist". `reraise: true` also raises when a node is missing.
    #
    # Only the leading "::" (the anchor) is dropped; any other empty node ("::Groups" or "Groups::" as a
    # node, from `/v2/::Groups`) makes the name invalid, as `Object.const_get` did.
    #
    # Same lookup as the `Object.const_get("A::B")` it replaces: the first node looks in Object and its
    # ancestors, the next ones in the module and its ancestors up to (not including) Object, so a nested
    # node never falls back to a top-level constant. `anchor:` is kept for the callers; resolution
    # always starts at Object, so `A::B` and `::A::B` are the same.
    #
    # Known limit: a file that loads fine but does not define its constant raises only on the first
    # lookup. The require succeeded, so the autoload is gone and later lookups answer nil (the fallback).
    # The boot check (PR-T3, `reraise: true`) is the guard for that case.
    def const_get(*nodes, anchor: false, reraise: false)
      name = nodes.flatten.join("::").delete_prefix("::")
      parts = name.split("::", -1)
      if parts.empty? || parts.any?(&:empty?)
        raise(NameError, "wrong constant name #{name}") if reraise

        return
      end

      parts.reduce(Object) do |mod, node|
        raise(TypeError, "#{mod.inspect} does not refer to class/module") unless mod.is_a?(Module)

        owner = const_owner(mod, node)
        unless owner
          raise(missing_const(mod, node)) if reraise

          break
        end

        owner.const_get(node, false)
      end
    end

    def const_owner(mod, node)
      chain = mod.equal?(Object) ? Object.ancestors : mod.ancestors.take_while { |anc| !anc.equal?(Object) }
      chain.find { |anc| anc.const_defined?(node, false) }
    rescue NameError
      # `const_defined?` does not load the autoload: its only NameError is a name that cannot be a constant.
      nil
    end

    def missing_const(mod, node)
      prefix = mod.equal?(Object) ? "" : "#{mod}::"
      NameError.new("uninitialized constant #{prefix}#{node}", node.to_sym, receiver: mod)
    end
    private_class_method :const_owner, :missing_const

    def web_exception?(error)
      error.class.ancestors[0].to_s.index("Riff::Exceptions::")
    end

    def error_desc(error)
      "#{error.class}: #{error.message}"
    end

    def record_errors(rec_errors)
      errors = {}
      rec_errors&.each { |k, v| errors[k] = v.uniq }
      errors
    end

    def log_error(error)
      Conf.logger.error(error_desc(error))
      Conf.logger.error(error.backtrace.to_a.join("\n"))
    end
  end
end
