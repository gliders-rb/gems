# frozen_string_literal: true

module Actionable
  module Steps
    # Runs another action class, threading parent instance variables in and child output fields back.
    class Action < Base
      # @param name [Class] the child action class
      # @param options [Object] +if:+ / +unless:+, +input:+ and +expose:+
      def initialize(name, **options)
        super
        @input_problem = nil
        @input_sources = read_input(@options[:input]).freeze
        @expose = @options[:expose]&.map(&:to_sym)&.freeze
      end

      # @return [String, nil] why +input:+ can't be used, nil when it can; the declaring action raises it, by name
      attr_reader :input_problem

      # @return [Symbol]
      def kind = :action

      # Runs the child with the +input:+ keywords, then absorbs or adopts its result.
      #
      # @param instance [Actionable::Action] the parent
      # @return [Hash{Symbol=>Object}, nil] the absorbed fields (incidental), nil when the child failed
      def call(instance)
        child = name.run(**input_keywords(instance))
        Measurement.adopt_child_history(child.history)
        instance.__send__(:take_child_result, child, expose)
      end

      private

      # The +input:+ keywords as +[keyword, :@ivar]+ or +[keyword, callable]+ pairs and the +expose:+ names as
      # Symbols (nil when not given) are worked out once, in +initialize+, so a frozen step runs too.
      attr_reader :input_sources, :expose

      def input_keywords(instance)
        keywords = {}
        input_sources.each do |keyword, source|
          keywords[keyword] = source.is_a?(Symbol) ? instance.instance_variable_get(source) : source.call(instance)
        end
        keywords
      end

      # Names and Hashes, in the order written (AC-B#nestedmap). A problem is noted, not raised, so the message
      # can name the action that declared the step.
      def read_input(input)
        pairs = []
        (input.is_a?(Hash) ? [input] : Array(input)).each do |entry|
          entry_pairs = input_entry_pairs(entry)
          return refuse_input(entry_pairs) if entry_pairs.is_a?(String)

          pairs.concat(entry_pairs)
        end
        twice = pairs.map(&:first).tally.find { |_, count| count > 1 }
        twice ? refuse_input("input: passes #{twice.first}: twice") : pairs
      end

      def input_entry_pairs(entry)
        case entry
        when Symbol, String then [[entry.to_sym, :"@#{entry}"]]
        when Hash then mapped_pairs(entry)
        else "input: takes names (Symbol or String) or a Hash of keyword => source, got #{described(entry)}"
        end
      end

      def mapped_pairs(map)
        pairs = []
        map.each do |keyword, source|
          return "input: keyword #{keyword.inspect} is not a Symbol or String" unless name_like?(keyword)

          resolved = mapped_source(source)
          return source_refusal(keyword, source) unless resolved

          pairs << [keyword.to_sym, resolved]
        end
        pairs
      end

      def mapped_source(source)
        return :"@#{source}" if name_like?(source)

        source if source.respond_to?(:call)
      end

      def source_refusal(keyword, source)
        "input: #{keyword}: takes an instance variable name (Symbol or String) or a callable, got #{described(source)}"
      end

      def refuse_input(problem)
        @input_problem = problem
        []
      end

      def name_like?(value) = value.is_a?(Symbol) || value.is_a?(String)

      def described(value) = "#{value.class} (#{value.inspect})"
    end
  end
end
