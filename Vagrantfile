# -*- mode: ruby -*-
# NEXO como Código - definición de las VM de todas las sedes.
# Lee config/nexo.yml; solo crea las sedes con "habilitada: true".
# Red: adaptador 1 = NAT (canal de gestión obligatorio de Vagrant),
#      adaptador 2 = MODO PUENTE (red de servicios, plan 10.10.0.0/16).
require 'yaml'

RAIZ = File.dirname(File.expand_path(__FILE__))
CFG  = YAML.load_file(File.join(RAIZ, 'config', 'nexo.yml'))
unless File.exist?(File.join(RAIZ, 'secrets', 'secretos.yml'))
  abort "[NEXO] Falta secrets/secretos.yml (copiar de secrets/secretos.example.yml)."
end

Vagrant.configure('2') do |config|
  config.vm.box_check_update = false

  CFG['sedes'].each do |clave, s|
    next unless s['habilitada']
    next if s['aprovisionamiento']   # sede con script propio (p. ej. sedes/coatepec/crear.ps1, VBoxManage)

    config.vm.define clave, primary: (clave == 'xalapa') do |m|
      m.vm.box      = s['box'] || CFG['vagrant']['box_debian']
      m.vm.box_architecture = 'amd64'   # bento publica amd64 y arm64
      # El nombre de host lo asigna Ansible (rol comun): el cambio de hostname de
      # Vagrant en Debian reinicia las interfaces de Docker y falla (ifup@br-*).

      # Adaptador en MODO PUENTE con MAC fija (Ansible la usa para ubicar la interfaz)
      m.vm.network 'public_network',
                   bridge: CFG['red']['adaptador_puente'],
                   mac: s['mac_puente'],
                   use_dhcp_assigned_default_route: false

      (s['puertos'] || []).each do |anfitrion, invitado|
        m.vm.network 'forwarded_port', host: anfitrion, guest: invitado,
                     host_ip: '127.0.0.1', auto_correct: false
      end

      m.vm.provider 'virtualbox' do |vb|
        vb.name   = "NEXO-#{s['hostname'].upcase}"
        vb.memory = s['memoria']
        vb.cpus   = s['cpus']
        vb.customize ['modifyvm', :id, '--nicpromisc2', 'allow-all']
        vb.customize ['modifyvm', :id, '--groups', '/NEXO']
        # Caché de E/S del anfitrión: evita timeouts del disco virtual en equipos con Hyper-V activo
        vb.customize ['storagectl', :id, '--name', 'SATA Controller', '--hostiocache', 'on']
      end

      if s['tipo'] == 'windows'
        m.vm.communicator = 'winrm'   # Integrante C completa este bloque
      else
        m.vm.provision 'bootstrap', type: 'shell', path: 'scripts/bootstrap-debian.sh'
        m.vm.provision 'ansible', type: 'ansible_local' do |a|
          a.provisioning_path  = '/vagrant/ansible'
          a.playbook           = s['playbook']
          a.install            = false
          a.compatibility_mode = '2.0'
          a.extra_vars         = { sede_clave: clave }
        end
      end
    end
  end
end
