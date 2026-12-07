require "csv"

module FishingGears
  class ImportFromCsv
    # Reads the master-data CSV into Rows: cells trimmed, "BND 16.00" read as 16.00, blank lines skipped. A Row that
    # cannot be read carries its errors instead of raising, so one run reports every bad line at once. Raises
    # InvalidFile for a file without the expected columns.
    class Parser
      class InvalidFile < StandardError; end

      COLUMNS = {
        "Local Name" => :local_name,
        "Fishing Gear" => :name,
        "Fishing Gear Type" => :gear_type,
        "Size" => :size,
        "Unit" => :unit,
        "Fishing Gear License Fee (BND)" => :fee
      }.freeze
      NUMERIC = %i[size fee].freeze

      Row = Data.define(:line, :attributes, :errors) do
        def name = attributes[:name]
        def key = Parser.key_for(name)
        def valid? = errors.empty?
      end

      # How a CSV name is matched to a gear in the DB: the same name ignoring case.
      def self.key_for(name) = name.to_s.downcase

      # Line numbers count the header as line 1, as a spreadsheet shows them.
      def self.call(path)
        read(path).each.with_index(2).filter_map { |record, line| parse_row(record, line) }
      end

      def self.read(path)
        table = CSV.read(path, headers: true, header_converters: ->(header) { header.to_s.strip },
                               encoding: "bom|utf-8")
        missing = COLUMNS.keys - table.headers
        raise InvalidFile, "Missing column(s): #{missing.join(', ')}" if missing.any?

        table
      end

      # nil for a blank line.
      def self.parse_row(record, line)
        values = COLUMNS.to_h { |header, attribute| [attribute, record[header].to_s.strip.presence] }
        return if values.values.none?

        errors = value_errors(values, line)
        numbers = errors.empty? ? NUMERIC.index_with { decimal(values[it]) } : {}
        Row.new(line:, attributes: values.merge(numbers), errors:)
      end

      def self.value_errors(values, line)
        errors = NUMERIC.filter_map { |attribute| number_error(values[attribute], attribute, line) }
        errors << "line #{line}: Fishing Gear is blank" if values[:name].nil?
        errors
      end

      # "BND 16.00" -> 16.00, "1,250" -> 1250, nil -> nil.
      def self.decimal(value)
        value && BigDecimal(value.sub(/\ABND\s*/i, "").delete(","))
      end

      def self.number_error(value, attribute, line)
        decimal(value)
        nil
      rescue ArgumentError
        "line #{line}: #{attribute} #{value.inspect} is not a number"
      end

      private_class_method :read, :parse_row, :value_errors, :decimal, :number_error
    end
  end
end
