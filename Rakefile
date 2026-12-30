# frozen_string_literal: true

require 'bundler/gem_tasks'
require 'rake/testtask'
require 'rubocop/rake_task'

Rake::TestTask.new(:test) do |t|
  t.libs << 'test'
  t.libs << 'lib'
  t.test_files = FileList['test/**/*_test.rb'].exclude('test/rendering/**/*')
  t.warning = false
end

Rake::TestTask.new('test:rendering') do |t|
  t.description = 'Measure the rendered grid in headless Chrome'
  t.libs << 'test'
  t.libs << 'lib'
  t.test_files = FileList['test/rendering/**/*_test.rb']
  t.warning = false
end

RuboCop::RakeTask.new

task default: %w[test test:rendering rubocop]
