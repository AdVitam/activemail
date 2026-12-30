# typed: false
# frozen_string_literal: true

module ActiveMail
  module PreheaderHelper
    HIDDEN_STYLE = 'display:none;visibility:hidden;mso-hide:all;font-size:1px;line-height:1px;' \
                   'max-height:0;max-width:0;opacity:0;overflow:hidden;'
    # Invisible padding: clients would otherwise complete a short preview with the body copy.
    # Apple Mail for iPhone ignores it without the last two characters.
    FILLER = '&#847;&zwnj;&nbsp;&#8199;&shy;'
    PREVIEW_LENGTH = 100

    # Inbox preview text; render it first in <body>.
    def activemail_preheader(text)
      return if text.blank?

      filler = (FILLER * [PREVIEW_LENGTH - text.length, 0].max).html_safe
      content_tag(:div, safe_join([text, filler]), style: HIDDEN_STYLE)
    end
  end
end
