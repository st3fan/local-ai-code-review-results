require 'minitest/autorun'
require 'tmpdir'
require 'open3'
require_relative '../scripts/validate_review'

class ReviewTest < Minitest::Test
  V = ReviewValidator
  def write(file, body)
    (@root + file).write(body)
  end

  def change(file, from, to)
    body = (@root + file).read
    assert_includes body, from
    write(file, body.sub(from) { to })
  end

  def setup
    @root = Pathname(Dir.mktmpdir)
    %w[observations groups].each { |dir| (@root + dir).mkdir }
    V::REQUIRED.each { |name| write(name, "# #{name}\nStage and model details.\n") }
    @one = 'observations/OBS-001.md'
    @two = 'observations/OBS-002.md'
    @group = 'groups/GRP-001.md'
    @a = "[OBS-001](#{@one})"
    @b = "[OBS-002](#{@two})"
    @g = "[GRP-001](#{@group})"
    write(@group, <<~MD)
      ---
      id: GRP-001
      title: "Operator guidance"
      members: [OBS-001, OBS-002]
      ---
      # Operator guidance
      Clarify setup. [OBS-001](../#{@one}) and [OBS-002](../#{@two}) are independent.
    MD
    [1,2].each do |n|
      id = "OBS-00#{n}"
      write("observations/#{id}.md", <<~MD)
        ---
        id: #{id}
        title: "Clarify step #{n}"
        type: documentation-gap
        area: "Setup"
        severity: informational
        confidence: high
        engineering_value: high
        effort: small
        status: untriaged
        group: GRP-001
        related: [OBS-00#{3-n}]
        depends_on: []
        duplicate_of: null
        register_ids: [REG-00#{n}]
        source_chapters: ["06-deployment.md"]
        source_model: null
        deployment_dependent: false
        knowledge_base_refs: []
        ---
        # #{id} — Clarify step #{n}
        #{V::SECTIONS.map { |section| "## #{section}\nDetails for step #{n}." }.join("\n")}
      MD
    end
    write('README.md', (V::REQUIRED.drop(1) + ['00-progress.md', @one,@two,@group]).map { |n| "[file](#{n})" }.join("\n"))
    write(V::REGISTER, <<~MD)
      | ID | Chapter and section | Concern | Evidence or limitation | Disposition | OBS links | Rationale |
      |---|---|---|---|---|---|---|
      | REG-001 | 06 Setup | Step one | Guide | documented | #{@a} | Clarify |
      | REG-002 | 06 Setup | Step two | Guide | documented | #{@b} | Clarify |
      | REG-003 | 06 Setup | Third step | Unknown | out-of-scope | — | Separate product |
    MD
    write(V::RECON, <<~MD)
      | Chapter and section | REG ID | Disposition | Canonical OBS link or exclusion reason | Follow-up |
      |---|---|---|---|---|
      | 06 Setup | REG-001 | documented | #{@a} | Edit |
      | 06 Setup | REG-002 | documented | #{@b} | Edit |
      | 06 Setup | REG-003 | out-of-scope | Separate product | None |
      Reconciliation 3/3
      #{(1..6).map { |n| "#{n}. Pass (manual)" }.join("\n")}
    MD
    write(V::CHAPTERS[10], <<~MD)
      | ID | Title | Type | Area | Severity | Confidence | Engineering value | Effort | Initial status | Group | Dependencies | Source model |
      |---|---|---|---|---|---|---|---|---|---|---|---|
      | #{@a} | Clarify step 1 | documentation-gap | Setup | informational | high | high | small | untriaged | GRP-001 | — | unknown |
      | #{@b} | Clarify step 2 | documentation-gap | Setup | informational | high | high | small | untriaged | GRP-001 | — | unknown |

      ## Type glossary
      documentation-gap means unclear instructions.
      ## High-value small-effort work
      #{@a}, #{@b}
      ## Duplicate map
      None
    MD
    write(V::CHAPTERS[11], "#{@g} — Setup (2) OBS-001 OBS-002")
    write(V::CHAPTERS[8], "#{@g} includes #{@a} and #{@b}.")
    write(V::CHAPTERS[9], <<~MD)
      | Total observations | 2 |
      | Groups | 1 |
      | Duplicates | 0 |
      | Type | documentation-gap | 2 |
      | Area | Setup | 2 |
      | Severity | informational | 2 |
      | Confidence | high | 2 |
      | Engineering value | high | 2 |
      | Effort | small | 2 |
    MD
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def report
    V.new(@root).run
  end

  def fails(pattern)
    assert_match pattern, report[:errors].join("\n")
  end

  def test_complete
    result = report
    assert_empty result[:errors]
    assert_empty result[:warnings]
    assert_equal 2, result[:counts]['canonical']
    assert_equal 3, result[:counts]['register']
  end

  def test_malformed_yaml
    change(@one, 'title:', 'title: [')
    fails(/invalid YAML/)
    change(@one, 'title: [', "title: foo\ntitle:")
    fails(/duplicate YAML key/)
  end

  def test_unsafe_yaml
    change(@two, 'area: ', 'area: &example ')
    fails(/anchors/)
    change(@two, '&example', '!ruby/object:Test')
    fails(/tags/)
  end

  def test_invalid_metadata
    change(@one, 'high', 'critical')
    change(@one, 'false', '"false"')
    change(@one, 'effort:', 'efforts:')
    fails(/invalid confidence/)
    fails(/invalid deployment_dependent/)
    fails(/missing field effort/)
  end

  def test_missing_artifacts_and_sections
    (@root + V::REGISTER).delete
    change(@one, '## Evidence', '## Other')
    fails(/missing or empty section Evidence/)
    fails(/register.md: missing/)
  end

  def test_inconsistent_register
    change(V::REGISTER, 'documented', 'pending')
    fails(/pending/)
    change(V::RECON, 'REG-002', 'REG-009')
    fails(/REG-002 missing or disagrees/)
  end

  def test_relationships
    change(@two, 'related: [OBS-001]', 'related: []')
    change(@group, 'OBS-001, OBS-002', 'OBS-001')
    fails(/not reciprocal/)
    fails(/at least two/)
    fails(/inconsistent membership/)
  end

  def test_cycle
    change(@one, 'depends_on: []', 'depends_on: [OBS-002]')
    change(@two, 'depends_on: []', 'depends_on: [OBS-001]')
    fails(/cycle/)
  end

  def test_bad_duplicate
    change(@one, 'duplicate_of: null', 'duplicate_of: OBS-002')
    fails(/earlier canonical/)
  end

  def test_indexes
    change(V::CHAPTERS[10], 'informational', 'low')
    change(V::CHAPTERS[9], 'observations | 2', 'observations | 3')
    fails(/severity differs/)
    fails(/incorrect canonical count/)
  end

  def test_triage
    (@root + 'triage/OBS-001').mkpath
    file = 'triage/OBS-001/001.md'
    write(file, <<~MD)
      ---
      id: OBS-001
      status: accepted
      actor: "Maintainer"
      decided_at: "2026-12-21T16:00:00Z"
      reason: "Useful"
      duplicate_of: null
      evidence: []
      ---
    MD
    assert_empty report[:errors]
    change(file, 'accepted', 'resolved')
    fails(/requires evidence/)
  end

  def test_duplicate_merged
    name = 'observations/OBS-003.md'
    copy = (@root + @one).read.gsub('OBS-001', 'OBS-003')
      .sub('duplicate_of: null', 'duplicate_of: OBS-001').sub('group: GRP-001', 'group: null')
      .sub('related: [OBS-002]', 'related: []').sub('REG-001', 'REG-003')
    write(name, copy)
    change(@one, 'REG-001', 'REG-001, REG-003')
    (@root + @one).open('a') { |f| f.puts '[OBS-003](OBS-003.md)' }
    (@root + 'README.md').open('a') { |f| f.puts "[OBS-003](#{name})" }
    change(V::REGISTER, 'out-of-scope | —', "merged | #{@a}")
    change(V::RECON, 'out-of-scope | Separate product', "merged | #{@a}")
    change(V::CHAPTERS[9], 'Duplicates | 0', 'Duplicates | 1')
    change(V::CHAPTERS[10], 'None', 'OBS-003 -> OBS-001')
    assert_empty report[:errors]
    assert_equal 1, report[:counts]['duplicates']
  end

  def test_totals_and_qa
    change(V::RECON, '3/3', '2/3')
    change(V::RECON, '6. Pass', '6. Unchecked')
    change(V::CHAPTERS[9], 'informational | 2', 'informational | 7')
    fails(/incorrect reconciliation total/)
    fails(/incomplete QA result/)
    fails(/incorrect severity count/)
  end

  def test_no_observations
    [@one, @two, @group].each { |file| (@root + file).delete }
    write('README.md', (V::REQUIRED - ['README.md']).map { |n| "[file](#{n})" }.join("\n"))
    [V::REGISTER,V::RECON].each do |file|
      write(file, (@root + file).read.lines.reject { |line| line.match?(/REG-00[12]/) }.join.sub('3/3','1/1'))
    end
    V::CHAPTERS.last(4).each { |file| write(file, "No observations.\n") }
    assert_empty report[:errors]
    assert_equal 0, report[:counts]['canonical']
  end

  def test_front_matter_starts_at_byte_one
    change(@one, '---', "\n---")
    fails(/byte one/)
  end

  def test_links_and_titles
    change('README.md', @one, 'missing.md')
    change(@two, '# OBS-002 — Clarify',' # Wrong')
    fails(/broken review link/)
    fails(/Markdown title differs/)
  end
  def test_group_totals
    write(V::CHAPTERS[11], "| #{@g} | 3 | OBS-001, OBS-002 |")
    fails(/count should be 2/)
  end

  def test_command_line
    script = File.expand_path('../scripts/validate_review.rb', __dir__)
    check = lambda do |expected, *args|
      output, stderr, status = Open3.capture3(RbConfig.ruby, script, '--json', *args, @root.to_s)
      assert_equal expected, status.exitstatus, stderr
      assert_equal expected.zero?, JSON.parse(output).fetch('valid')
    end
    check.call(0, '--strict')
    change(V::CHAPTERS[9], 'Groups | 1', 'Groups | one')
    check.call(0)
    check.call(1, '--strict')
    change(@two, 'id: OBS-002', 'id: OBS-001')
    check.call(1)
  end

  def alternate_layout
    (@root + @group).delete
    (@root + 'groups').rmdir
    write(V::CHAPTERS[11], "| GRP-001 | Guidance | #{@a}, #{@b} | 2 | 2 informational |")
    change('README.md', "[file](#{@group})", '')
    change(V::CHAPTERS[8], @g, 'GRP-001')
    change(V::CHAPTERS[10], 'Engineering value | Effort', 'Value / effort')
    2.times { change(V::CHAPTERS[10], 'high | small', 'high / small') }
    write(V::RECON, <<~MD)
      | Disposition | Count | Register IDs |
      |---|---|---|
      | documented | 2 | All rows except REG-003 |
      | out-of-scope | 1 | REG-003 |
    MD
    write('13-validation.md', (1..6).map { |n| "| Step #{n} | **PASS** |" }.join("\n"))
    (@root + 'README.md').open('a') { |f| f.puts "\n[QA](13-validation.md)" }
    {V::CHAPTERS[10]=>'11-observation-index.md', V::CHAPTERS[11]=>'10-groups.md',
     V::RECON=>'12-reconciliation.md'}.each do |original, actual|
      (@root + original).rename(@root + actual)
      change('README.md', original, actual)
    end
  end

  def test_alternate_layout_keeps_independent_verdicts
    alternate_layout
    result = report
    assert_equal 'FAIL', result[:structure][:status]
    assert_equal 'PASS', result[:integrity][:status], result.inspect
    assert_equal 1, result[:counts]['groups']
    assert_equal 2, result[:counts]['register_links']
    refute_match(/broken review link/, result[:errors].join)
    cmd = [RbConfig.ruby, File.expand_path('../scripts/validate_review.rb', __dir__), '--json']
    [[], ['--integrity-only']].each_with_index do |flags, index|
      out, _, status = Open3.capture3(*cmd, *flags, @root.to_s)
      assert_equal 1-index, status.exitstatus
      assert_equal 'PASS', JSON.parse(out).dig('integrity', 'status')
    end
  end

  def test_alternate_layout_checks_data
    alternate_layout
    change('10-groups.md', '2 informational', '2 high')
    change('11-observation-index.md', 'high / small', 'low / large')
    change('12-reconciliation.md', 'documented | 2', 'documented | 9')
    result = report[:integrity]
    assert_equal 'FAIL', result[:status]
    diagnostics = result[:errors].join("\n")
    assert_match(/severity profile/, diagnostics)
    assert_match(/engineering_value differs/, diagnostics)
    assert_match(/effort differs/, diagnostics)
    assert_match(/documented count/, diagnostics)
  end

  def test_missing_register_is_one_root_cause
    (@root + V::REGISTER).delete
    result = report
    assert_equal 'INCOMPLETE', result[:integrity][:status]
    assert_equal 1, result[:errors].size
    assert_match(/register.md: missing/, result[:errors].first)
  end

  def test_malformed_record_does_not_trigger_orphan_errors
    change(@one, 'title:', 'title: [')
    result = report
    assert_equal 'FAIL', result[:structure][:status]
    assert_equal 'INCOMPLETE', result[:integrity][:status]
    assert_equal 1, result[:errors].size
  end

  def test_alternate_layout_does_not_hide_broken_links
    alternate_layout
    change('README.md', '13-validation.md', 'missing.md')
    assert_match(/broken review link/, report[:integrity][:errors].join)
  end
  def test_alternate_group_relationships
    alternate_layout
    file = '10-groups.md'
    (@root + file).open('a') { |f| f.puts "\n- Dependencies (1): OBS-002 depends on OBS-001." }
    assert_match(/depends_on list differs/, report[:integrity][:errors].join)
  end
end
