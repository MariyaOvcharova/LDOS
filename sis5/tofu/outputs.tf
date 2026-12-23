output "network" {
  description = "Laptop network used for the bridged adapter"
  value       = "${data.external.host_net.result.adapter}: laptop ${data.external.host_net.result.ip}/${data.external.host_net.result.prefix}, gateway ${data.external.host_net.result.gateway}"
}

output "vms" {
  description = "Created VMs and their current addresses"
  value = { for name, vm in var.vms : name => {
    role       = vm.role
    mac        = vm.mac
    ipv4       = local.vm_ip[name] != "" ? local.vm_ip[name] : "none (this network gives VMs no DHCP)"
    link_local = data.external.vm_ip[name].result.link_local
    ssh        = "ssh -i .generated/sis5_ed25519 -p ${vm.ssh_port} ${var.vm_user}@127.0.0.1"
    app        = "http://localhost:${vm.app_port}/health"
  } }
}
