#!/usr/bin/env ruby
# frozen_string_literal: true

require 'psych'
require 'json'
require 'optparse'
require 'pathname'
require 'date'

class ReviewValidator
  CHAPTERS = %w[00-progress 01-project-overview 02-source-inventory
    03-security-architecture 04-security-controls 05-dependencies 06-deployment
    07-test-coverage 08-recommendations 09-executive-summary 10-observation-index
    11-observation-groups].map { |n| "#{n}.md" }.freeze
  REGISTER = 'observation-register.md'
  RECON = 'observation-reconciliation.md'
  REQUIRED = CHAPTERS + ['README.md', REGISTER, RECON]
  OBS = /\AOBS-\d{3,}\z/
  GRP = /\AGRP-\d{3,}\z/
  REG = /\AREG-\d{3,}\z/
  TEXT = /\S/
  TYPE = /\A[a-z][a-z0-9]*(?:-[a-z0-9]+)*\z/
  LEVEL = %w[high medium low]
  FIELDS = {
    'id'=>OBS, 'title'=>TEXT, 'type'=>TYPE, 'area'=>TEXT,
    'severity'=>LEVEL + ['informational'], 'confidence'=>LEVEL,
    'engineering_value'=>LEVEL, 'effort'=>%w[small medium large],
    'status'=>['untriaged'], 'group'=>[:nullable, GRP],
    'related'=>[:list, OBS], 'depends_on'=>[:list, OBS],
    'duplicate_of'=>[:nullable, OBS], 'register_ids'=>[:required_list, REG],
    'source_chapters'=>[:required_list, CHAPTERS], 'source_model'=>[:nullable, TEXT],
    'deployment_dependent'=>[true, false, nil], 'knowledge_base_refs'=>[:list, TEXT]
  }
  GROUP = {'id'=>GRP, 'title'=>TEXT, 'members'=>[:required_list, OBS]}
  EVENT = {
    'id'=>OBS, 'actor'=>TEXT, 'reason'=>TEXT, 'decided_at'=>TEXT,
    'status'=>%w[untriaged accepted planned in-progress resolved risk-accepted deferred
                 not-applicable false-positive duplicate],
    'duplicate_of'=>[:nullable, OBS], 'evidence'=>[:list, TEXT]
  }
  SECTIONS = ['Summary', 'Expected property', 'Current implementation', 'Evidence',
              'Rationale', 'Existing mitigations', 'Applicability', 'Recommendation',
              'Verification', 'Assumptions and limitations', 'References']
  attr_reader :errors, :warnings

  def initialize(path)
    @root = Pathname(path).realpath
    @errors, @warnings = [], []
    @layout, @skipped, @invalid = [], [], []
    @docs, @links, @obs, @groups = {}, {}, {}, {}
  end

  def error(file, message)
    @errors << "#{file}: #{message}"
  end

  def layout(file, message)
    @layout << "#{file}: #{message}"
  end

  def warn_at(file, message)
    @warnings << "#{file}: #{message}"
  end

  def self.valid?(value, rule)
    return value.is_a?(String) && rule.match?(value) if rule.is_a?(Regexp)
    case rule.first
    when :nullable
      value.nil? || valid?(value, rule.last)
    when :list, :required_list
      value.is_a?(Array) && (rule.first == :list || !value.empty?) &&
        value.uniq == value && value.all? { |item| valid?(item, rule.last) }
    else
      rule.include?(value)
    end
  end

  # Reject YAML features that a plain hash loader would discard or expand.
  def metadata(file, schema)
    text = @docs[file]
    return unless text
    match = text.match(/\A---\n(.*?)^---[ \t]*(?:\n|\z)/m)
    unless match
      layout(file, 'missing YAML front matter at byte one or closing ---')
      return
    end
    yaml = match[1]
    stream = Psych.parse_stream(yaml)
    root = stream.children.first&.root
    unless stream.children.size == 1 && root.is_a?(Psych::Nodes::Mapping)
      layout(file, 'expected a single YAML mapping')
      return
    end
    nodes = [root]
    until nodes.empty?
      node = nodes.pop
      if node.is_a?(Psych::Nodes::Alias) || node.anchor || node.tag
        layout(file, 'YAML aliases, anchors and tags are forbidden')
        return
      end
      if node.is_a?(Psych::Nodes::Mapping)
        keys = node.children.each_slice(2).map { |k, _| k.value if k.scalar? }
        if keys.include?(nil) || keys.uniq != keys || keys.include?('<<')
          layout(file, 'invalid or duplicate YAML key')
          return
        end
      end
      nodes.concat(node.children || [])
    end
    data = Psych.safe_load(yaml)
    before = @layout.length
    (data.keys - schema.keys).each { |key| layout(file, "unknown field #{key.inspect}") }
    schema.each do |key, rule|
      if !data.key?(key)
        layout(file, "missing field #{key}")
      elsif !self.class.valid?(data[key], rule)
        layout(file, "invalid #{key} (check type, allowed values and list uniqueness)")
      end
    end
    return unless @layout.length == before
    @docs[file] = match.post_match
    data
  rescue Psych::Exception, SystemStackError, ArgumentError => e
    layout(file, "invalid YAML (#{e.class})")
    nil
  end

  def read(file)
    path = @root + file
    if path.symlink? || !path.file?
      error(file, 'missing or not a regular file')
      return
    end
    text = path.binread.force_encoding('UTF-8')
    unless text.valid_encoding? && !text.strip.empty?
      error(file, 'expected nonempty UTF-8 Markdown')
      return
    end
    @docs[file] = text.gsub("\r\n", "\n")
  rescue SystemCallError => e
    error(file, e.message)
  end

  def entries(dir, optional = false)
    path = @root + dir
    return [] if optional && !path.exist?
    if path.symlink? || !path.directory?
      error(dir, 'missing or unsafe directory')
      return []
    end
    path.children.map { |p| p.basename.to_s }.sort
  end

  def plain(text)
    text.gsub(/\[([^\]]+)\]\([^)]+\)/, '\1').delete('*~`').strip
  end

  def prose(file)
    # Avoid treating sample links and headings in fenced excerpts as report data.
    @docs.fetch(file, '').gsub(/^ {0,3}(`{3,}|~{3,})[^\n]*\n.*?^ {0,3}\1[ \t]*$/m, '')
  end

  def check_sections(file, data)
    body = prose(file)
    title = plain(body[/^#\s+(.+)$/, 1].to_s).sub(/\AOBS-\d+\s*[-–—:]\s*/, '')
    layout(file, 'Markdown title differs from YAML title') unless title == plain(data['title'])
    headings = body.split(/^[#]{2,6}[ \t]+(.+?)[ \t]*$/).drop(1)
    sections = headings.each_slice(2).map { |name, content| [plain(name).downcase, content.to_s.strip] }.to_h
    SECTIONS.each do |name|
      layout(file, "missing or empty section #{name}") if sections[name.downcase].to_s.empty?
    end
  end

  def collect(dir, pattern, schema, records)
    entries(dir).each do |name|
      file = "#{dir}/#{name}"
      id = File.basename(name, '.md')
      unless name.end_with?('.md') && pattern.match?(id)
        layout(file, 'unexpected filename') unless name.start_with?('.')
        next
      end
      read(file)
      data = metadata(file, schema)
      unless data
        @invalid << id
        next
      end
      error(file, "id must match filename #{id}") unless data['id'] == id
      records[id] = data
      check_sections(file, data) if dir == 'observations'
      layout(file, 'empty Markdown body') if @docs[file].strip.empty?
    end
  end

  # Resolve roles once. Preserve the real filename for link checks and messages.
  def resolve(expected, pattern)
    return expected if @docs.key?(expected)
    matches = @docs.keys.grep(pattern)
    if matches.size == 1
      layout(expected, "found #{matches.first} instead")
      return matches.first
    end
    layout(expected, matches.empty? ? 'missing required report' : "ambiguous alternatives: #{matches.join(', ')}")
    @skipped << "dependent checks for #{expected}"
    nil
  end

  def load_reports
    entries('.').grep(/\.md\z/).each { |file| read(file) }
    @index = resolve(CHAPTERS[10], /\A(?:\d+-)?observation-index\.md\z/)
    @group_index = resolve(CHAPTERS[11], /\A(?:\d+-)?(?:observation-)?groups\.md\z/)
    @recon = resolve(RECON, /\A(?:\d+-)?(?:observation-)?reconciliation\.md\z/)
    @qa = @docs.keys.find { |f| f.match?(/\A(?:\d+-)?validation\.md\z/) }
    (REQUIRED - [RECON, CHAPTERS[10], CHAPTERS[11]]).each do |file|
      next if @docs.key?(file) || (@root + file).exist?
      layout(file, 'missing required report')
      @skipped << "dependent checks for #{file}"
    end
  end

  def local_file?(path)
    current = @root
    path.each_filename do |part|
      current += part
      return false if current.symlink?
    end
    current.file?
  end

  def check_links
    broken = Hash.new { |h,k| h[k] = [] }
    @docs.each_key do |file|
      @links[file] = []
      prose(file).scan(/\[[^\]\n]*\]\(([^)\s]+)(?:\s+"[^"]*")?\)/).flatten.each do |href|
        next if href.start_with?('#', '?') || href.match?(/\A[a-z][\w+.-]*:/i)
        path = Pathname(file).dirname.join(href.split(/[?#]/).first).cleanpath
        if path.absolute? || path.each_filename.first == '..'
          warn_at(file, "outside review, check manually: #{href}")
        elsif @docs.key?(path.to_s) || local_file?(path)
          @links[file] << path.to_s
        elsif path.extname == '.md'
          broken[path.to_s] << file
        end
      end
    end
    broken.each do |path, refs|
      next if REQUIRED.include?(path) && !@docs.key?(path) && @skipped.include?("dependent checks for #{path}")
      error(path, "broken review link from #{refs.uniq.join(', ')}")
      @invalid << File.basename(path, '.md') if path.start_with?('observations/')
    end
    return unless @docs.key?('README.md')
    missing = @docs.keys - ['README.md'] - @links['README.md']
    missing.group_by { |f| File.dirname(f) }.each do |dir, files|
      layout('README.md', "missing direct links to #{files.size} files in #{dir} (e.g. #{files.first})")
    end
  end

  def collect_groups
    if (@root + 'groups').directory?
      collect('groups', GRP, GROUP, @groups)
    else
      layout('groups', 'missing directory for individual GRP files')
    end
    @inventory = {}
    return unless @group_index
    rows(@group_index).each do |row|
      id = ids(row.first.to_s, 'GRP').first
      next unless id
      members = ids(row.drop(1).join(' '))
      next if members.empty?
      error(@group_index, "repeated group #{id}") if @inventory.key?(id)
      @inventory[id] = members
      profile = plain(row.last).scan(/(\d+)\s+(high|medium|low|informational)\b/i)
      check_severity(@group_index, id, members.map { |m| @obs[m] }, profile) if profile.any?
      row.map { |cell| plain(cell) }.grep(/\A\d+\z/).each do |count|
        error(@group_index, "#{id} count should be #{members.size}") unless count.to_i == members.size
      end
    end
    fallback = @inventory.keys - @groups.keys
    unless fallback.empty?
      layout('groups', "#{fallback.size} group definitions only in #{@group_index}") if (@root + 'groups').directory?
      fallback.each { |id| @groups[id] = {'members'=>@inventory[id]} }
    end
  end

  def obs_file(id)
    "observations/#{id}.md"
  end

  def graph
    @canonical = @obs.reject { |_, row| row['duplicate_of'] }
    @obs.each do |id, row|
      file = obs_file(id)
      target = row['duplicate_of']
      if target
        error(file, 'duplicate must point directly to an earlier canonical ID') unless
          @canonical.key?(target) && target[4..-1].to_i < id[4..-1].to_i
        error(file, 'redirect group and relationships to canonical ID') if
          row['group'] || (row['related'] + row['depends_on']).any?
        if @canonical[target]
          error(file, 'canonical observation missing duplicate backlink') unless @links[obs_file(target)].include?(file)
          error(file, 'canonical observation missing merged register IDs') unless
            (row['register_ids'] - @canonical[target]['register_ids']).empty?
        end
        next
      end
      group = row['group']
      error(file, "missing or inconsistent membership in #{group}") if group && @groups.any? && !@invalid.include?(group) && !@groups.dig(group, 'members')&.include?(id)
      %w[related depends_on].each do |field|
        row[field].each do |other|
          next if @invalid.include?(other)
          if other == id || !@canonical.key?(other)
            error(file, "#{field} must target a different canonical observation: #{other}")
          elsif field == 'related' && !@canonical[other]['related'].include?(id)
            error(file, "related link to #{other} is not reciprocal")
          end
        end
      end
    end
    @groups.each do |id, group|
      file = "groups/#{id}.md"
      file = @group_index unless @docs.key?(file)
      error(file, 'group needs at least two members') if group['members'].size < 2
      group['members'].each do |member|
        next if @invalid.include?(member)
        error(file, "inconsistent member #{member}") unless @canonical.dig(member, 'group') == id
        error(file, "missing link to #{member}") unless @links[file].include?(obs_file(member))
      end
    end
    pending = @canonical.transform_values { |row| row['depends_on'] }
    until pending.empty?
      ready = pending.select { |_, deps| (deps & pending.keys).empty? }.keys
      if ready.empty?
        error('depends_on', "unresolved cycle affecting #{pending.keys.join(', ')}")
        break
      end
      ready.each { |id| pending.delete(id) }
    end
  end

  def rows(file)
    prose(file).lines.map do |line|
      next unless line.include?('|')
      line.strip.sub(/^\|/, '').sub(/\|$/, '').split(/(?<!\\)\|/, -1).map(&:strip)
    end.compact
  end

  def ids(text, prefix = 'OBS')
    text.scan(/\b#{prefix}-\d{3,}\b/).uniq
  end

  def ledger(file)
    result = {}
    recon = file == @recon
    width = recon ? 5 : 7
    records = rows(file)
    header = records.index do |cells|
      cells.size == width && plain(cells[recon ? 2 : 4]).downcase == 'disposition'
    end
    unless header && records[header+1]&.size == width && records[header+1].all? { |v| v.match?(/\A:?-+:?\z/) }
      layout(file, "expected V4 #{width}-column table with Disposition header and separator")
      @skipped << "dependent checks for #{file}"
      return nil
    end
    records.drop(header+2).each do |cells|
      key = plain(cells[recon ? 1 : 0].to_s)
      break if cells.all? { |v| v.match?(/\A:?-+:?\z/) }
      next unless cells.size == width || key.start_with?('REG')
      next if cells.any? { |v| plain(v).downcase == 'disposition' }
      unless cells.size == width && REG.match?(key)
        error(file, "invalid register row #{key.inspect}")
        next
      end
      error(file, "duplicate #{key}") if result.key?(key)
      state = plain(cells[recon ? 2 : 4])
      target = cells[recon ? 3 : 5]
      required = recon ? [0,3] : [1,2,3,6]
      error(file, "#{key} missing required content") if required.any? { |i| plain(cells[i]).empty? }
      mapped = ids(target)
      case state
      when 'documented', 'merged'
        error(file, "#{key} needs canonical OBS links") if mapped.empty?
        mapped.each do |id|
          next if @invalid.include?(id)
          error(file, "#{key} missing Markdown link to #{id}") unless target.match?(/\]\((?:\.\/)?observations\/#{id}\.md(?:#[^)]*)?\)/)
          error(file, "#{key} has no reverse mapping from canonical #{id}") unless @canonical.dig(id, 'register_ids')&.include?(key)
        end
      when 'insufficient-evidence', 'out-of-scope'
        error(file, "#{key} excluded but mapped to an observation") if mapped.any?
        error(file, "#{key} missing exclusion reason") if recon && plain(target).match?(/\A(-|—|n\/a|none)\z/i)
      else
        error(file, "#{key} unresolved or invalid disposition #{state.inspect}")
      end
      result[key] = [state, mapped.sort]
    end
    result
  end

  def summary_reconciliation
    layout(@recon, 'aggregate dispositions instead of required per-REG reconciliation table')
    seen = []
    rows(@recon).each do |row|
      next unless row.size == 3 && row[1].match?(/\A\d+\z/)
      state = plain(row[0]).downcase.split.first
      next unless %w[documented merged out-of-scope insufficient-evidence pending].include?(state)
      expected = @register.select { |_, entry| entry.first == state }.keys.sort
      seen << state
      error(@recon, "#{state} count should be #{expected.size}") unless row[1].to_i == expected.size
      listed = ids(row[2], 'REG')
      next if listed.empty?
      listed = @register.keys - listed if row[2].match?(/all rows except/i)
      error(@recon, "#{state} register IDs disagree with register") unless listed.sort == expected
    end
    missing = @register.values.map(&:first).uniq - seen
    error(@recon, "missing disposition totals: #{missing.join(', ')}") unless missing.empty?
  end

  def reconcile
    @register = @docs[REGISTER] && ledger(REGISTER)
    if @register && @recon
      if rows(@recon).any? { |r| r.size == 5 && plain(r[2]).downcase == 'disposition' }
        other = ledger(@recon)
        if other
          (@register.keys | other.keys).each do |key|
            error(@recon, "#{key} missing or disagrees with register") unless other[key] == @register[key]
          end
        end
      elsif rows(@recon).any? { |r| r.first.to_s.casecmp?('disposition') }
        summary_reconciliation
      else
        layout(@recon, 'missing reconciliation table')
        @skipped << 'reconciliation table comparison'
      end
    end
    if @register
      @canonical.each do |id, data|
        data['register_ids'].each do |key|
          error(obs_file(id), "#{key} missing register backlink") unless @register.dig(key, 1)&.include?(id)
        end
      end
    end
    qa_file = @qa || @recon
    if qa_file
      statuses = prose(qa_file).lines.grep(/\b(pass|fail|unchecked)\b/i)
      layout(qa_file, 'expected six QA check results (pass, fail or unchecked)') if statuses.size < 6
      statuses.each do |line|
        error(qa_file, "incomplete QA result: #{line.strip}") if plain(line).match?(/(?:^|[|:]|^[-*]|^\d+[.)])\s*(fail|unchecked)\b/i)
      end
    end
    if @recon && @register
      totals = prose(@recon).lines.grep(/dispos|complet|reconcil/i).join.scan(/(\d+)\s*\/\s*(\d+)/)
      warn_at(@recon, 'verify reconciliation totals manually') if totals.empty? && !prose(@recon).include?('Disposition | Count')
      totals.each do |done, total|
        unless done.to_i == @register.size && total.to_i == @register.size
          error(@recon, "incorrect reconciliation total #{done}/#{total}, expected #{@register.size}/#{@register.size}")
        end
      end
    end
    error(CHAPTERS[0], 'review declared incomplete') if prose(CHAPTERS[0]).match?(/(?:status|phase)\s*:\s*incomplete/i)
  end

  def check_index
    return unless @index
    table = rows(@index)
    head = table.index { |r| r.any? { |cell| plain(cell).casecmp?('severity') } }
    unless head
      if @canonical.any?
        layout(@index, 'missing canonical table with severity column')
        @skipped << 'index field comparisons'
      end
      return
    end
    aliases = {'initial_status'=>'status', 'dependencies'=>'depends_on',
               'model'=>'source_model', 'value'=>'engineering_value'}
    header = table[head].map do |cell|
      name = plain(cell).downcase.gsub(/\s*\/\s*/, '/').tr(' -', '__')
      aliases.fetch(name, name)
    end
    fields = %w[title type area severity confidence engineering_value effort status group depends_on source_model]
    missing = fields - header
    missing -= %w[engineering_value effort] if header.include?('value/effort')
    layout(@index, "missing columns: #{missing.join(', ')}") unless missing.empty?
    seen = []
    table.drop(head+2).each do |row|
      break if row.all? { |cell| cell.match?(/\A:?-+:?\z/) }
      id = ids(row.first.to_s).first
      next unless id
      next if @invalid.include?(id)
      if !@canonical.key?(id)
        error(@index, "noncanonical ID #{id} in main table")
        next
      end
      error(@index, "repeated #{id}") if seen.include?(id)
      seen << id
      layout(@index, "#{id} missing row link") unless row.first.include?(obs_file(id))
      data = @canonical[id]
      cells = header.zip(row).to_h
      if cells['value/effort']
        cells['engineering_value'], cells['effort'] = cells['value/effort'].split(/\s*\/\s*/, 2)
      end
      if cells['deployment_dependent']
        expected = data['deployment_dependent']
        values = {true=>%w[yes true], false=>%w[no false], nil=>%w[unknown null]}
        error(@index, "#{id} deployment flag differs from YAML") unless values[expected].include?(plain(cells['deployment_dependent']).downcase)
      end
      ((fields + ['register_ids']) & cells.keys).each do |field|
        cell = cells[field].to_s
        value = data[field]
        ok = case field
             when 'depends_on' then ids(cell).sort == value.sort
             when 'register_ids' then ids(cell, 'REG').sort == value.sort
             when 'group' then ids(cell, 'GRP') == [value].compact
             else value.nil? || plain(cell).casecmp?(plain(value))
             end
        error(@index, "#{id} #{field} differs from YAML") unless ok
      end
    end
    absent = @canonical.keys - seen
    error(@index, "missing observations: #{absent.join(', ')}") unless absent.empty?
    index_text = prose(@index)
    model = index_text[/`source_model` value for every row is `([^`]+)`/, 1]
    if model && @canonical.values.any? { |row| row['source_model'] != model }
      error(@index, 'shared source_model differs from observation YAML')
    end
    table.each do |row|
      next unless row.size == 3 && OBS.match?(row.first) && @canonical.key?(row.first)
      %w[source_chapters knowledge_base_refs].each_with_index do |key, i|
        paths = row[i+1].scan(/`([^`]+\.md)`/).flatten
        error(@index, "#{row.first} #{key} differs from YAML") unless paths.sort == @canonical[row.first][key].sort
      end
    end
    layout(@index, 'missing type glossary') unless index_text.match?(/glossary|type definitions/i)
    layout(@index, 'missing high-value small-effort view') unless index_text.match?(/high[- ]value|quick wins/i)
    @obs.each do |id, data|
      next unless data['duplicate_of']
      error(@index, "missing duplicate mapping for #{id}") unless index_text.lines.any? do |line|
        (ids(line) & [id, data['duplicate_of']]).size == 2
      end
    end
  end

  def indexes
    check_index
    if @group_index
      text = prose(@group_index)
      expected_files = @groups.keys.map { |id| "groups/#{id}.md" }.select { |f| @docs.key?(f) }
      unlinked = expected_files - @links.fetch(@group_index, [])
      layout(@group_index, "missing #{unlinked.size} group links") unless unlinked.empty?
      missing = @canonical.keys - ids(text)
      error(@group_index, "missing observations: #{missing.join(', ')}") unless missing.empty?
      @inventory.each do |id, members|
        next unless @docs.key?("groups/#{id}.md") && @groups[id]
        error(@group_index, "#{id} member list differs from group file") if members.sort != @groups[id]['members'].sort
      end
      missing_groups = @groups.keys - ids(text, 'GRP')
      error(@group_index, "missing groups: #{missing_groups.join(', ')}") unless missing_groups.empty?
    end
    if @links.key?(CHAPTERS[8])
      missing = @canonical.keys.reject { |id| @links[CHAPTERS[8]].include?(obs_file(id)) }
      layout(CHAPTERS[8], "missing #{missing.size} observation links") unless missing.empty?
      missing = @groups.keys.reject { |id| @links[CHAPTERS[8]].include?("groups/#{id}.md") ||
        prose(CHAPTERS[8]).match?(/\[#{id}\]\(/) }
      layout(CHAPTERS[8], "missing #{missing.size} group links") unless missing.empty?
    end
    [@index, @group_index, CHAPTERS[8]].compact.each do |file|
      (ids(prose(file)) - @obs.keys - @invalid).each { |id| error(file, "unknown #{id}") }
    end
    check_totals
  end

  def check_severity(file, id, members, profile)
    return if members.include?(nil)
    actual = profile.map { |n, severity| [severity.downcase, n.to_i] }.to_h
    expected = members.group_by { |item| item['severity'] }.transform_values(&:length)
    error(file, "wrong severity profile for #{id || 'total'}") unless actual.reject { |_, n| n.zero? } == expected
  end

  def check_profiles(file, seen)
    group_ids = []
    rows(file).each do |row|
      next unless row.size == 3 && plain(row[1]).match?(/\A\d+\z/)
      id = ids(row.first, 'GRP').first
      total = plain(row.first).casecmp?('total')
      next unless total || id
      if id
        group_ids << id
        next if @groups.empty?
        unless @groups.key?(id)
          error(file, "unknown summary group #{id}")
          next
        end
      end
      members = total ? @canonical.values : @groups[id]['members'].map { |key| @canonical[key] }
      next if members.include?(nil)
      error(file, "wrong count for #{id || 'total'}") unless members.length == plain(row[1]).to_i
      seen << 'canonical' if total
      profile = plain(row[2]).scan(/(\d+)\s+(high|medium|low|informational)\b/i)
      next if profile.empty?
      check_severity(file, id, members, profile)
      @counts['severity'].each_key { |label| seen << ['severity', label] } if total
    end
    if group_ids.any? && @groups.any?
      error(file, 'summary group list disagrees with inventory') unless group_ids.sort == @groups.keys.sort
      seen << 'groups'
    end
  end

  def check_totals
    @counts = {'canonical'=>@canonical.size, 'groups'=>@groups.size, 'duplicates'=>@obs.size-@canonical.size}
    %w[type area severity confidence engineering_value effort].each do |dim|
      @counts[dim] = @canonical.values.group_by { |r| r[dim] }.transform_values(&:size)
    end
    # Only compare explicit numeric tables. Prose may use a different layout.
    return unless @docs[CHAPTERS[9]] && @invalid.empty?
    seen = []
    check_profiles(CHAPTERS[9], seen)
    rows(CHAPTERS[9]).each do |row|
      if row.size == 3 && plain(row.last).match?(/\A\d+\z/)
        field = plain(row[0]).downcase.tr(' -', '__')
        breakdown = @counts[field]
        if breakdown.is_a?(Hash)
          label = plain(row[1])
          expected = breakdown.find { |key, _| key.casecmp?(label) }
          if (expected ? expected.last : 0) != plain(row.last).to_i
            error(CHAPTERS[9], "incorrect #{field} count for #{label}")
          end
          seen << [field, expected.first] if expected
        end
      end
      next unless row.size == 2 && plain(row.last).match?(/\A\d+\z/)
      label = plain(row.first).downcase
      key = case label
            when /\A(?:total |canonical |total canonical )?observations\z/ then 'canonical'
            when /\A(?:total )?groups\z/ then 'groups'
            when /\A(?:total )?duplicates\z/ then 'duplicates'
            end
      seen << key if key
      error(CHAPTERS[9], "incorrect #{key} count, expected #{@counts[key]}") if key && plain(row.last).to_i != @counts[key]
    end
    if @canonical.any?
      unchecked = []
      @counts.each do |key, count|
        needed = count.is_a?(Hash) ? count.keys.map { |label| [key, label] } : [key]
        unchecked << key unless (needed - seen).empty?
      end
      warn_at(CHAPTERS[9], "verify totals manually: #{unchecked.join(', ')}") unless unchecked.empty?
    end
  end

  # Compare explicit claims in a consolidated group report with the YAML graph.
  def check_relationships
    return unless @group_index && @invalid.empty?
    expected = {'related'=>[], 'depends_on'=>[]}
    @canonical.each do |id, row|
      row['related'].each { |other| expected['related'] << [id,other].sort }
      row['depends_on'].each { |other| expected['depends_on'] << [id,other] }
    end
    prose(@group_index).lines.each do |line|
      field = if line.match?(/reciprocal related pairs/i)
                'related'
              elsif line.match?(/dependencies\s*\(\d+\)/i)
                'depends_on'
              end
      next unless field
      pairs = line.scan(/(OBS-\d+)\s+(?:↔|depends on)\s+(OBS-\d+)/)
      next if pairs.empty?
      pairs.map!(&:sort) if field == 'related'
      size = line[/\((\d+)\)/, 1]
      if (size && size.to_i != pairs.length) || pairs.sort != expected[field].uniq.sort
        error(@group_index, "#{field} list differs from observation YAML")
      end
    end
  end

  def triage
    entries('triage', true).each do |id|
      next if id.start_with?('.')
      error('triage', "unknown observation #{id}") unless @obs.key?(id)
      previous = -1
      entries("triage/#{id}").each do |name|
        file = "triage/#{id}/#{name}"
        error(file, 'invalid or unordered event sequence') unless name.match?(/\A\d{2,}\.md\z/) && name.to_i > previous
        previous = name.to_i
        read(file)
        row = metadata(file, EVENT)
        unless row
          @skipped << "triage checks for #{file}"
          next
        end
        error(file, 'wrong event ID') unless row['id'] == id
        begin
          DateTime.iso8601(row['decided_at'])
        rescue ArgumentError
          error(file, 'invalid decided_at')
        end
        error(file, 'resolution requires evidence') if row['status'] == 'resolved' && row['evidence'].empty?
        target = row['duplicate_of']
        if row['status'] == 'duplicate'
          error(file, 'invalid duplicate target') unless @canonical.key?(target) && target != id
        elsif target
          error(file, 'unexpected duplicate target')
        end
      end
    end
  end

  def run
    load_reports
    collect('observations', OBS, FIELDS, @obs)
    collect_groups
    CHAPTERS.each do |file|
      next unless @docs[file]
      layout(file, 'chapter contains headings only') if prose(file).lines.reject { |l| l.start_with?('#') }.join.strip.empty?
    end
    progress = prose(CHAPTERS[0])
    warn_at(CHAPTERS[0], 'verify stage handoffs and model information manually') unless
      !@docs.key?(CHAPTERS[0]) || progress.match?(/stage/i) && progress.match?(/model/i)
    check_links
    graph
    check_relationships
    reconcile
    indexes
    triage
    if @register
      @counts['register'] = @register.size
      @counts['dispositions'] = @register.values.group_by(&:first).transform_values(&:size)
      @counts['register_links'] = @register.values.sum { |_, ids| ids.size }
    end
    @counts['related_pairs'] = @canonical.sum { |id, r| r['related'].count { |other| other > id && @canonical.dig(other, 'related')&.include?(id) } }
    if @invalid.empty?
      @counts['source_chapters'] = @canonical.values.sum { |row| row['source_chapters'].size }
      @counts['knowledge_base_refs'] = @canonical.values.sum { |row| row['knowledge_base_refs'].size }
    end
    @counts['dependencies'] = @canonical.values.sum { |r| r['depends_on'].size }
    @skipped << "checks relying on unavailable records: #{@invalid.join(', ')}" if @invalid.any?
    if @groups.empty? && @canonical.values.any? { |r| r['group'] }
      @skipped << 'group membership'
      layout('groups', 'no definitions for assigned groups') if @group_index && (@root + 'groups').directory?
    end
    integrity = errors.any? ? 'FAIL' : (@skipped.empty? ? 'PASS' : 'INCOMPLETE')
    {counts: @counts, errors: @layout + errors, warnings: warnings,
     structure: {status: @layout.empty? ? 'PASS' : 'FAIL', errors: @layout},
     integrity: {status: integrity, errors: errors, skipped: @skipped}}
  end
end

if $PROGRAM_NAME == __FILE__
  json = strict = integrity_only = false
  cli = OptionParser.new do |opts|
    opts.banner = 'Usage: ruby scripts/validate_review.rb [--json] [--strict] [--integrity-only] REVIEW_DIRECTORY'
    opts.on('--integrity-only', 'Ignore layout deviations for the exit code; still report them') { integrity_only = true }
    opts.on('--json', 'Print machine-readable diagnostics and computed counts') { json = true }
    opts.on('--strict', 'Fail on warnings as well as errors') { strict = true }
  end
  begin
    cli.parse!
    raise OptionParser::InvalidArgument, 'provide one review directory' unless ARGV.size == 1 && File.directory?(ARGV[0])
    report = ReviewValidator.new(ARGV[0]).run
    ok = report[:integrity][:status] == 'PASS' && (integrity_only || report[:structure][:status] == 'PASS')
    ok = false if strict && report[:warnings].any?
    if json
      puts JSON.pretty_generate(report.merge(valid: ok))
    else
      [:structure, :integrity].each do |section|
        result = report[section]
        puts "#{section.capitalize}: #{result[:status]} (#{result[:errors].size} errors)"
        result[:errors].each { |msg| puts "  ERROR #{msg}" }
      end
      report[:integrity][:skipped].each { |msg| puts "  SKIP #{msg}" }
      report[:warnings].each { |msg| puts "WARN  #{msg}" }
      puts "Counts: #{report[:counts].select { |_, v| v.is_a?(Integer) }.to_json}"
      puts "#{ok ? 'PASS' : 'FAIL'} (#{integrity_only ? 'integrity only' : 'full V4'})"
    end
    exit(ok ? 0 : 1)
  rescue OptionParser::ParseError, SystemCallError => e
    warn e.message, cli.to_s
    exit 2
  end
end
