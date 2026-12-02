# frozen_string_literal: true

require "active_support"
require_relative "token"
require_relative "location"

module BetterHtml
  module Tokenizer
    class HtmlLodash
      attr_reader :tokens
      attr_reader :parser

      cattr_accessor :lodash_escape, :lodash_evaluate, :lodash_interpolate
      self.lodash_escape = /(?:\[\%)=(.+?)(?:\%\])/m
      self.lodash_evaluate = /(?:\[\%)(.+?)(?:\%\])/m
      self.lodash_interpolate = /(?:\[\%)!(.+?)(?:\%\])/m

      def initialize(buffer)
        @buffer = buffer
        @parser = HtmlTokenizer::Parser.new
        @tokens = []
        scan!
      end

      private

      def scan!
        source = @buffer.source
        pos = 0 # byte offset of the first character not yet tokenized

        while pos < source.bytesize
          if source.byteindex(scan_pattern, pos)
            match_data = Regexp.last_match
            pos = match_data.byteoffset(0).last

            pre_match = match_data[:pre_patch]
            add_text(pre_match) if pre_match.present?

            match = match_data[:match]

            if (code = lodash_escape.match(match))
              add_lodash_tokens("=", code.captures[0])
            elsif (code = lodash_interpolate.match(match))
              add_lodash_tokens("!", code.captures[0])
            elsif (code = lodash_evaluate.match(match))
              add_lodash_tokens(nil, code.captures[0])
            else
              raise "unexpected match"
            end

            @parser.append_placeholder(match)
          else
            # `pos` is a byte offset but is used as a character index here, just
            # as the StringScanner implementation used StringScanner#pos. Kept on
            # purpose so tokens stay identical, although multibyte text before
            # the last tag makes this drop or shorten the trailing text.
            text = source[pos..]

            add_text(text) unless text.blank?

            break
          end
        end
      end

      def scan_pattern
        @scan_pattern ||= begin
          patterns = [
            lodash_escape,
            lodash_interpolate,
            lodash_evaluate,
          ].map(&:source).join("|")
          Regexp.new("(?<pre_patch>.*?)(?<match>" + patterns + ")", Regexp::MULTILINE)
        end
      end

      def add_text(text)
        @parser.parse(text) do |type, begin_pos, end_pos, _line, _column|
          add_token(type, begin_pos: begin_pos, end_pos: end_pos)
        end
      end

      def add_lodash_tokens(indicator, code)
        pos = @parser.document_length

        add_token(:lodash_begin, begin_pos: pos, end_pos: pos + 2)
        pos += 2

        if indicator
          add_token(:indicator, begin_pos: pos, end_pos: pos + indicator.length)
          pos += indicator.length
        end

        add_token(:code, begin_pos: pos, end_pos: pos + code.length)
        pos += code.length

        add_token(:lodash_end, begin_pos: pos, end_pos: pos + 2)
      end

      def add_token(type, begin_pos: nil, end_pos: nil)
        token = Token.new(
          type: type,
          loc: Location.new(@buffer, begin_pos, end_pos),
        )
        @tokens << token
        token
      end
    end
  end
end
