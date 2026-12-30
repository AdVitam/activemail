# frozen_string_literal: true

require 'test_helper'

# Tables that only close when a template condition holds break the whole email: random rows look
# for the combinations that nobody thought of.
class GridBalanceTest < ActiveMailTest
  ROWS = 600
  COMMENTS = ['<!-- note -->', '<!-- <p>old</p> -->', '<!-- <columns>old</columns> -->', '<!--[if mso]><p>x</p><br><![endif]-->',
              '<raw><!-- <td>old</td> --></raw>', '<raw>{# note #}</raw>',
              '<!--[if mso]><img src="a.png"><v:rect style="width:9px" /><![endif]-->',
              '<raw><!--[if mso]><table><tr><td>x</td></tr></table><![endif]--></raw>'].freeze
  MARKERS = ['', '', "\n  ", *COMMENTS].freeze
  SIZES = ['', '', ' large="3"', ' large="4"', ' large="6"', ' large="8"', ' small="6" large="6"'].freeze
  CONDITION = /\{% if a %\}(.*?)\{% endif %\}/m
  STRUCTURE = %r{<(/?)(table|tbody|tr|td|div)\b}

  def setup
    super
    @random = Random.new(42)
  end

  def test_a_condition_never_unbalances_a_row_of_columns
    assert_balanced { row { column } }
  end

  def test_a_condition_never_unbalances_a_row_of_columns_inside_an_outlook_table
    next_cell = ['', '<!--[if mso]></td><td><![endif]-->']
    assert_balanced do
      "<!--[if mso]><table><tr><td><![endif]-->#{pick(next_cell)}#{row { column }}#{pick(next_cell)}<!--[if mso]></td></tr></table><![endif]-->"
    end
  end

  def test_a_condition_on_an_authored_cell_never_unbalances_a_row
    assert_balanced do
      cells = Array.new(1 + @random.rand(3)) { @random.rand(2).zero? ? column : maybe_conditional('<td>x</td>') }
      cells.join(pick(MARKERS))
    end
  end

  private

  def assert_balanced
    ROWS.times do
      source = "<container><row>#{yield}</row></container>"
      output = render(source)

      [true, false].each do |met|
        html = output.gsub(CONDITION) { met ? Regexp.last_match(1) : '' }

        { 'Outlook' => outlook(html), 'other clients' => html }.each do |client, seen|
          assert balanced?(seen.gsub(/<!--.*?-->/m, '')), "#{client}, condition #{met}: #{source}"
        end
      end
    end
  end

  def row
    Array.new(1 + @random.rand(4)) { maybe_conditional(yield) }.join(pick(["\n", '', ' ']))
  end

  def column
    nested = @random.rand(6).zero? ? '<row><columns>in</columns></row>' : 'x'
    "<columns#{pick(SIZES)}>#{nested}</columns>"
  end

  def maybe_conditional(content)
    content = [pick(MARKERS), content, pick(MARKERS)].join
    return content unless @random.rand(3).zero?

    [pick(MARKERS), '<raw>{% if a %}</raw>', content, '<raw>{% endif %}</raw>', pick(MARKERS)].join
  end

  def pick(values)
    values.sample(random: @random)
  end

  def outlook(html)
    html.gsub(/<!--\[if mso\]>(.*?)<!\[endif\]-->/m, '\1')
  end

  def balanced?(html)
    open = []
    html.scan(STRUCTURE) do |slash, tag|
      next open.push(tag) if slash.empty?
      return false unless open.pop == tag
    end
    open.empty?
  end
end
