# frozen_string_literal: true

require 'json'
require_relative 'parser'
require_relative 'report'

module Ledger
  # Runs `ledger`. See docs/cli.md for the contract.
  class CLI
    USAGE = <<~TEXT
      Usage: ledger report [--account NAME] [--since DATE] [--until DATE] [--format text|json] FILE...

        --account NAME       Report only this account.
        --since DATE         Include entries on or after DATE (YYYY-MM-DD).
        --until DATE         Include entries on or before DATE (YYYY-MM-DD).
        --format text|json   Print text (default) or JSON with balances in cents.
    TEXT

    def initialize(arguments, out: $stdout, err: $stderr, input: $stdin)
      @arguments = arguments.dup
      @out = out
      @err = err
      @input = input
      @files = []
      @options = {}
    end

    def run
      return help if @arguments.include?('--help')

      command = @arguments.shift
      raise Error, "unknown command: #{command}" unless command == 'report'

      parse_options
      raise Error, 'no files given' if @files.empty?

      first = date_option('--since')
      last = date_option('--until')
      raise Error, '--until precedes --since' if first && last && last < first

      format = @options.fetch('--format', 'text')
      raise Error, '--format must be text or json' unless %w[text json].include?(format)

      report = Report.new(entries, @options['--account'], since: first, until_date: last)
      if format == 'json'
        @out.puts JSON.generate(since: first&.iso8601, until: last&.iso8601, balances: report.balances)
      else
        @out.print report.to_text
      end
      0
    rescue Error => e
      @err.puts "ledger: #{e.message}"
      2
    end

    private

    def help
      @out.print USAGE
      0
    end

    def parse_options
      until @arguments.empty?
        argument = @arguments.shift
        name, value = argument.split('=', 2)
        case name
        when '--account', '--since', '--until', '--format'
          value ||= @arguments.shift unless @arguments.first&.start_with?('--')
          raise Error, "#{name} needs a value" if value.nil? || value.empty?

          @options[name] = value
        when /\A--/ then raise Error, "unknown option: #{name}"
        else @files << argument
        end
      end
    end

    def date_option(name)
      value = @options[name] or return
      raise Error, "#{name} requires YYYY-MM-DD" unless /\A\d{4}-\d{2}-\d{2}\z/.match?(value)

      Date.iso8601(value)
    rescue Date::Error
      raise Error, "invalid date for #{name}"
    end

    def entries
      @files.flat_map { |file| Parser.parse(read(file), file) }
    end

    def read(file)
      file == '-' ? @input.read : File.read(file)
    rescue SystemCallError
      raise Error, "cannot read #{file}"
    end
  end
end
