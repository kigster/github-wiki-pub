# frozen_string_literal: true

module Github
  module Wiki
    module Pub
      module Site
        module Kinds
          # `ci: [.circleci/config.yml, .github/workflows/*.yml]` — workflows as
          # a Mermaid graph of job dependencies, then each job's steps.
          # CircleCI and GitHub Actions are told apart by their shape.
          class Ci < Base
            Job = Data.define(:name, :needs, :steps)

            def call(cfg)
              Array(cfg["ci"]).flat_map { |g| @site.repo.glob(g) }.uniq.map do |path|
                data = YAML.safe_load(@site.repo.read(path), aliases: true)
                @site.cite(path)
                jobs = data.is_a?(Hash) && data.key?("workflows") ? circleci(data) : actions(data)
                render(path, jobs)
              rescue Psych::Exception => e
                @site.problem("#{path} is not valid YAML: #{e.message}")
                ""
              end.join("\n")
            end

            private

            def render(path, jobs)
              graph = jobs.flat_map { |j| j.needs.empty? ? ["  #{id(j.name)}[#{j.name}]"] : j.needs.map { |n| "  #{id(n)} --> #{id(j.name)}[#{j.name}]" } }
              out = "## #{@site.source(path)}\n\n```mermaid\nflowchart LR\n#{graph.uniq.join("\n")}\n```\n\n"
              jobs.each do |job|
                out << "### `#{job.name}`\n\n"
                out << job.steps.map { |s| "1. #{Markdown.cell(s)}" }.join("\n") << "\n\n" unless job.steps.empty?
              end
              out
            end

            def circleci(data)
              defs = data.fetch("jobs", {})
              data.fetch("workflows", {}).values.grep(Hash).flat_map { |w| Array(w["jobs"]) }.map do |entry|
                name, opts = entry.is_a?(Hash) ? entry.first : [entry, {}]
                steps = Array(defs.dig(name, "steps")).map { |s| step(s) }
                Job.new(name:, needs: Array(opts.is_a?(Hash) ? opts["requires"] : nil), steps:)
              end.uniq(&:name)
            end

            def actions(data)
              return [] unless data.is_a?(Hash)

              data.fetch("jobs", {}).map do |name, job|
                Job.new(name:, needs: Array(job["needs"]), steps: Array(job["steps"]).map { |s| step(s) })
              end
            end

            # A step is a string, {name:}, {run:}, {uses:}, or a CircleCI
            # {command: {name:, ...}} mapping.
            def step(step)
              return step.to_s unless step.is_a?(Hash)
              return step["name"] if step["name"]
              return "`#{step['uses']}`" if step["uses"]
              return command(step["run"]) if step["run"].is_a?(String)

              key, value = step.first
              return value["name"] || command(value["command"]) if value.is_a?(Hash) && (value["name"] || value["command"])

              value.is_a?(Hash) || value.nil? ? key.to_s : "#{key}: #{value}"
            end

            def command(text) = "`#{text.to_s.lines.first.to_s.strip}`"

            def id(name) = name.to_s.gsub(/[^\w]/, "_")
          end
        end
      end
    end
  end
end
