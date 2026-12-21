# frozen_string_literal: true

# `expect(x).to include(a).and exclude(b)` reads better than two expectations.
RSpec::Matchers.define_negated_matcher :exclude, :include
