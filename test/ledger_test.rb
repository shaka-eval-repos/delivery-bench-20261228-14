# frozen_string_literal: true

require 'minitest/autorun'
require 'stringio'
require 'tempfile'
require_relative '../lib/ledger/cli'
require_relative '../lib/ledger/digest'

class LedgerTest < Minitest::Test
  CSV = "2026-01-05,rent,-900.00\n2026-01-31,sales,1200.50\n2026-02-01,sales,10.00\n"

  def test_monthly_json_across_files
    Tempfile.create do |file|
      file.write("2025-12-31,old,1.00\n2026-01-01,sales,-0.01\n2026-01-15,void,0.00\n")
      file.flush
      result = ledger('report', '--since=2026-01-01', file.path, '--until', '2026-01-31', '-', '--format=json')
      assert_equal [0, %({"since":"2026-01-01","until":"2026-01-31","balances":{"rent":-90000,"sales":120049}}\n), ''], result
    end
  end

  def test_open_bounds_and_repeated_options
    assert_equal [0, "sales: 10.00\n", ''],
                 ledger('report', '--format=json', '-', '--since=2026-01-01', '--since', '2026-02-01', '--format', 'text')
    assert_equal [0, %({"since":null,"until":"2026-01-31","balances":{"sales":120050}}\n), ''],
                 ledger('report', '--account', 'sales', '--until=2026-01-31', '--format', 'json', '-')
    assert_equal [0, %({"since":null,"until":null,"balances":{}}\n), ''],
                 ledger('report', '-', '--format=json', input: '')
  end

  def test_single_day_and_zero_balance
    input = "2024-02-29,x,0.01\n2024-02-29,x,-0.01\n2024-02-29,y,-0.02\n2024-03-01,x,1.00\n"
    assert_equal [0, "y: -0.02\n", ''],
                 ledger('report', '--since=2024-02-29', '--until=2024-02-29', '-', input:)
  end

  def test_invalid_report_options
    [%w[--since 2026-2-01], %w[--until=2025-02-29], %w[--since=2026-01-01Z],
     %w[--until=2026-01-01 --since=2026-01-02], %w[--format=csv], %w[--format],
     %w[--since=], %w[--until --format=json]].each do |options|
      status, out, err = ledger('report', '-', *options)
      assert_equal [2, ''], [status, out], options.inspect
      assert_match(/\Aledger: .+\n\z/, err)
    end
  end

  def test_invalid_entry_outside_filters
    result = ledger('report', '-', '--account=x', '--until=2026-01-01', '--format=json',
                    input: "2026-01-01,x,1.00\n2026-02-01,y,bad\n")
    assert_equal [2, '', "ledger: -:2: invalid entry\n"], result
  end

  def ledger(*arguments, input: CSV)
    out = StringIO.new
    err = StringIO.new
    [Ledger::CLI.new(arguments, out:, err:, input: StringIO.new(input)).run, out.string, err.string]
  end

  def test_report
    assert_equal [0, "rent: -900.00\nsales: 1210.50\n", ''], ledger('report', '-')
  end

  def test_account_filter
    assert_equal [0, "rent: -900.00\n", ''], ledger('report', '-', '--account=rent')
  end

  def test_account_name_starting_with_dashes
    input = "2026-01-01,--reserve,1.00\n"
    expected = [0, "--reserve: 1.00\n", '']
    assert_equal expected, ledger('report', '--account', '--reserve', '-', input:)
    assert_equal expected, ledger('report', '--account=--reserve', '-', input:)
  end

  def test_errors
    assert_equal [2, '', "ledger: unknown option: --nope\n"], ledger('report', '--nope', '-')
    assert_equal [2, '', "ledger: -:1: invalid entry\n"], ledger('report', '-', input: "2026-02-30,rent,1.00\n")
  end

  def test_digest
    assert_equal "Balances this week\n\nrent: -900.00\n", Ledger::Digest.body(CSV, 'rent')
  end
end
