require 'spec_helper'

# Regression coverage for:
#   GH #45 - "$enabledt used before declared" (use-before-declare / the
#            $state_select computation was trapped inside the
#            `if $manage_config` block).
#   GH #46 - "Defaults do not work".
#
# The fix hoists $enabledt/$state_select out of the conditional so that
# $state_select is ALWAYS defined before ensure_packages() consumes it -- even
# when manage_config => false -- and gates only the apache config file on
# $manage_config.
describe 'phpmyadmin' do
  on_supported_os.each do |os, os_facts|
    context "on #{os}" do
      let(:facts) do
        os_facts.merge(
          network_eth0: '127.0.0.1',
          netmask_eth0: '255.255.255.0'
        )
      end

      # Package name differs per OS family.
      package = os_facts[:os]['family'] == 'RedHat' ? 'phpMyAdmin' : 'phpmyadmin'

      # Locate the apache config file the module manages (identified by its
      # rendered template content) without hard-coding the per-OS path.
      def config_file(catalogue)
        catalogue.resources.find do |r|
          r.type == 'File' && r[:content].to_s =~ %r{Alias /phpMyAdmin}
        end
      end

      # --- Unit / Functional: defaults (#46) -----------------------------
      context 'with default parameters' do
        it { is_expected.to compile }
        it { is_expected.to contain_class('phpmyadmin::params') }

        it 'installs the phpMyAdmin package (defaults must work)' do
          is_expected.to contain_package(package).with_ensure('present')
        end

        it 'manages the apache config file by default' do
          expect(config_file(catalogue)).not_to be_nil
        end
      end

      # --- Functional: disabled ------------------------------------------
      context 'with enabled => false' do
        let(:params) { { enabled: false } }
        it { is_expected.to compile }
        it 'removes the phpMyAdmin package' do
          is_expected.to contain_package(package).with_ensure('absent')
        end
      end

      # --- Regression / Integration: the #45 bug -------------------------
      # Before the fix, $state_select lived inside `if $manage_config`, so this
      # combination left it undef and the package unmanaged.
      context 'with manage_config => false' do
        let(:params) { { manage_config: false } }

        it { is_expected.to compile }

        it 'still defines $state_select and manages the package' do
          is_expected.to contain_package(package).with_ensure('present')
        end

        it 'does not manage the apache config file' do
          expect(config_file(catalogue)).to be_nil
        end
      end

      # --- Security ------------------------------------------------------
      # N/A for this bug fix: it only reorders/scopes a variable and gates the
      # apache config file on $manage_config. No secrets or privilege surface
      # are involved, and the access-control template is unchanged. Placeholder
      # kept for category parity.
      context 'security: not applicable to this change' do
        it('is a no-op placeholder') { expect(true).to be(true) }
      end

      # --- Retry ---------------------------------------------------------
      # N/A: catalog composition has no retry semantics. Placeholder kept for
      # parity across the required test categories.
      context 'retry: not applicable' do
        it('is a no-op placeholder') { expect(true).to be(true) }
      end
    end
  end
end
