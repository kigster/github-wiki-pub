# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module Site
        # Home, _Sidebar and _Footer: drawn from the page tree once every
        # page exists, so neither can list a page that was never built.
        class Chrome
          # @param site [Builder]
          def initialize(site)
            @site = site
            @config = site.config
          end

          # The footer as configured, with {title} and {repo} filled in and
          # {date} left in place: what Writer.comparable masks in _Footer.md.
          #
          # @param config [Config]
          # @return [String]
          def self.footer_template(config)
            # Block form: a title or URL holding \& or \0 must not read as a backreference.
            config.footer.gsub("{title}") { config.title }.gsub("{repo}") { config.repo_url }
          end

          # @param pages [Array<Page>] appended to in place
          def add(pages)
            tops = pages.reject(&:parent)
            pages.unshift(home(pages, tops))
            pages << Page.build(title: "_Sidebar", body: sidebar(pages, tops), chrome: true)
            pages << Page.build(title: "_Footer", body: footer, chrome: true)
          end

          private

          def home(pages, tops)
            home = @config.home
            body = +""
            body << "#{@config.tagline}\n\n" unless @config.tagline.empty?
            Array(home["from"]).each { |entry| body << @site.lift_entry(entry) << "\n" }
            body << "#{home['intro'].strip}\n\n" if home["intro"]
            body << "## Contents\n\n"
            body << Markdown.table(["Section", "What it covers", "Pages"], tops.map do |p|
              [@site.page_link(p.title), Markdown.cell(p.purpose), descendants(pages, p.title).size + 1]
            end)
            Page.build(title: "Home", body:, purpose: nil, sources: Array(home["from"]).filter_map { |e| e["file"] })
          end

          def sidebar(pages, tops)
            out = "**[#{@config.title}](#{@site.links.href('Home')})**\n\n"
            tops.each { |p| out << tree(pages, p, 0) }
            out
          end

          def tree(pages, page, depth)
            out = "#{'  ' * depth}- #{@site.page_link(page.title)}\n"
            return out if !page.sidebar || depth + 1 >= @config.sidebar_depth

            pages.select { |c| c.parent == page.title }.each { |c| out << tree(pages, c, depth + 1) }
            out
          end

          def footer
            date = @site.repo.last_commit_date(@site.used.to_a + [@config.path, @config.renderers].compact)
            "#{self.class.footer_template(@config).gsub('{date}') { date }}\n"
          end

          def descendants(pages, title)
            kids = pages.select { |p| p.parent == title }
            kids + kids.flat_map { |k| descendants(pages, k.title) }
          end
        end
      end
    end
  end
end
