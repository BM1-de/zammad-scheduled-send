module ScheduledSend
  # Newer releases on GitHub: a daily check for the admin package page, and the
  # download and installation behind `rake scheduled_send:update`.
  class UpdateCheck
    PACKAGE  = 'ScheduledSend'.freeze
    RELEASES = 'https://api.github.com/repos/BM1-de/zammad-scheduled-send/releases/latest'.freeze
    ENABLED  = 'scheduled_send_update_check'.freeze
    LATEST   = 'scheduled_send_latest_release'.freeze

    class Error < StandardError; end

    def self.run
      return if !Setting.get(ENABLED)

      remember(latest_release)
    rescue Error => e
      Rails.logger.info e.message
    end

    # Installs a newer release without migrations and asset build; those
    # follow with zammad:package:post_install. Returns true if one was installed.
    def self.install_latest
      installed = Package.find_by(name: PACKAGE)&.version
      release   = latest_release

      if !newer?(release['version'], installed)
        puts "#{PACKAGE} #{installed} is up to date."
        return false
      end
      raise Error, "#{PACKAGE} #{release['version']}: the release has no .zpm file" if release['zpm_url'].blank?

      response = UserAgent.get(release['zpm_url'], {}, { open_timeout: 10, read_timeout: 60, total_timeout: 120 })
      raise Error, "#{PACKAGE}: download failed (#{response.code || response.error})" if !response.success?

      content = response.body.dup.force_encoding('UTF-8')
      if JSON.parse(content)['version'] != release['version']
        raise Error, "#{PACKAGE}: the downloaded file is not version #{release['version']}"
      end

      puts "Installing #{PACKAGE} #{release['version']} (installed: #{installed})..."
      UserInfo.ensure_current_user_id do
        Package.install(string: content)
        remember(release)
      end
      true
    end

    def self.info
      installed = Package.find_by(name: PACKAGE)&.version
      latest    = Setting.get(LATEST).presence || {}

      {
        installed:        installed,
        latest:           latest['version'],
        url:              latest['url'],
        checked_at:       latest['checked_at'],
        update_available: Setting.get(ENABLED) ? newer?(latest['version'], installed) : false,
      }
    end

    def self.latest_release
      response = UserAgent.get(
        RELEASES, {},
        { json: true, open_timeout: 5, read_timeout: 10, total_timeout: 20, headers: { 'Accept' => 'application/vnd.github+json' } }
      )
      raise Error, "#{PACKAGE}: GitHub could not be asked for the latest release (#{response.code || response.error})" if !response.success?

      version = response.data['tag_name'].to_s.delete_prefix('v')
      raise Error, "#{PACKAGE}: unexpected release tag #{response.data['tag_name'].inspect}" if !Gem::Version.correct?(version)

      zpm = Array(response.data['assets']).pluck('browser_download_url').find { |url| url.to_s.end_with?('.zpm') }
      { 'version' => version, 'url' => response.data['html_url'], 'zpm_url' => zpm }
    end

    def self.remember(release)
      Setting.set(LATEST, { 'version' => release['version'], 'url' => release['url'], 'checked_at' => Time.zone.now.iso8601 })
    end

    def self.newer?(latest, installed)
      return false if latest.blank? || installed.blank?

      Gem::Version.new(latest) > Gem::Version.new(installed)
    rescue ArgumentError
      false
    end
  end
end
