# frozen_string_literal: true

module NewApp
  # Extracts every armored public key block from the guide. AWS indents
  # them inside list items, so each block loses its own indentation.
  class AwsKeyBlocks
    BLOCK = /^([ \t]*)-----BEGIN PGP PUBLIC KEY BLOCK-----\n.*?^\1-----END PGP PUBLIC KEY BLOCK-----$/m

    def call(page)
      blocks = page.to_enum(:scan, BLOCK).map { dedent(Regexp.last_match) }
      raise KeyCheckFailed, 'No PGP public key block found in the AWS CLI install guide.' if blocks.empty?

      blocks
    end

    private

    def dedent(match)
      indent = match[1].length
      match[0].lines.map { |line| line.strip.empty? ? "\n" : line[indent..] }.join.chomp + "\n"
    end
  end
end
