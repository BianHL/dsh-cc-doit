# Operate on the active profile's rules extension. Verge renders it on reapply.
require 'yaml'
require 'json'
require 'fileutils'
require 'tempfile'

def load_yaml(path)
  YAML.safe_load(File.read(path), [], [], true) || {}
end

def replace(path, content)
  Tempfile.create('cc-doit', File.dirname(path)) do |f|
    f.write(content)
    f.close
    File.rename(f.path, path)
  end
end

begin
  action, root, state, group, standalone = ARGV
  standalone = nil if standalone.to_s.empty?
  journal = File.join(state, 'verge-route.json')
  FileUtils.mkdir_p(state)
  File.open(journal + '.lock', 'a', 0600) do |lock|
    lock.flock(File::LOCK_EX)
    saved = JSON.parse(File.read(journal)) if File.exist?(journal)
    if action == 'rollback' && !saved
      puts JSON.generate(status: 'no-saved-change')
      exit
    end
    if action == 'rollback'
      path = saved.fetch('path')
    elsif standalone
      path = File.realpath(standalone)
    else
      index = load_yaml(File.join(root, 'profiles.yaml'))
      items = index.fetch('items')
      profile = items.find { |p| p['uid'] == index['current'] }
      uid = profile.fetch('option').fetch('rules')
      item = items.find { |p| p['uid'] == uid && p['type'] == 'rules' }
      name = item.fetch('file')
      raise 'invalid extension path' unless File.basename(name) == name
      path = File.join(root, 'profiles', name)
    end
    raw = File.read(path)
    config = load_yaml(path)
    key = standalone ? 'rules' : 'prepend'
    prepend = config.fetch(key, [])
    if action == 'status'
      runtime_config = standalone ? config : load_yaml(File.join(root, 'clash-verge.yaml'))
      puts JSON.generate(controller_socket: runtime_config['external-controller-unix'], managed: !!saved, active_profile: saved && saved['path'] == path,
                         rules: saved && saved['rules'], configured: !!(saved && saved['path'] == path && prepend.take(4) == saved['rules']))
    elsif action == 'apply'
      raise 'invalid proxy group' if group.to_s.strip.empty? || group.match?(/[,\r\n]/)
      groups = (standalone ? config : load_yaml(File.join(root, 'clash-verge.yaml'))).fetch('proxy-groups')
      raise 'unknown proxy group' unless groups.any? { |g| g['name'] == group }
      rules = %w[anthropic.com claude.ai claude.com claudeusercontent.com].map { |d| "DOMAIN-SUFFIX,#{d},#{group}" }
      after = config.merge(key => rules + prepend).to_yaml
      if saved
        raise 'rollback existing changes first' unless saved['path'] == path && saved['rules'] == rules && [saved['before'], saved['after']].include?(raw)
        after = saved['after']
      else
        replace(journal, JSON.generate(path: path, rules: rules, before: raw, after: after))
      end
      replace(path, after) unless raw == after
      puts JSON.generate(status: 'configured-reapply-profile')
    else
      raise 'rules file changed since apply; backup retained' unless [saved['before'], saved['after']].include?(raw)
      replace(path, saved['before']) unless raw == saved['before']
      File.unlink(journal)
      puts JSON.generate(status: 'restored-reapply-profile')
    end
  end
rescue StandardError => e
  warn "Clash Verge rules: #{e.class}: #{e.message.lines.first}" unless e.is_a?(Psych::SyntaxError)
  exit 2
end
