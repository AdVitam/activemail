# typed: false
# frozen_string_literal: true

module ActiveMail
  module PreheaderHelper
    HIDDEN_STYLE = 'display:none;visibility:hidden;mso-hide:all;font-size:1px;line-height:1px;' \
                   'max-height:0;max-width:0;opacity:0;overflow:hidden;'
    # Invisible padding: clients would otherwise complete a short preview with the body copy.
    # &#8199; is for Yahoo and AOL. https://parcel.io/blog/preheader-spacing
    FILLER = '&#847;&zwnj;&nbsp;&#8199;'
    # For Apple Mail on iPhone. After all the others: Outlook for Windows shows it as a hyphen.
    LAST_FILLER = '&shy;'
    PREVIEW_LENGTH = 100

    # Inbox preview text; render it first in <body>.
    def activemail_preheader(text)
      return if text.blank?

      text = ERB::Util.html_escape(text)
      # `content_for` returns escaped text: an apostrophe would count for five characters.
      missing = [PREVIEW_LENGTH - Nokogiri::HTML.fragment(text).text.length, 0].max
      filler = ((FILLER * missing) + (LAST_FILLER * missing)).html_safe
      content_tag(:div, safe_join([text, filler]), style: HIDDEN_STYLE)
    end
  end
end
