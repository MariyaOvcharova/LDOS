output "vms" {
  description = "Created VMs: internal IP, SSH from the laptop, web site"
  value = { for name, vm in var.vms : name => {
    role        = vm.role
    internal_ip = vm.ip
    ssh         = "ssh -i .generated/sis5_ed25519 -p ${vm.ssh_port} ${var.vm_user}@127.0.0.1"
    web         = "http://localhost:${vm.app_port}/"
  } }
}

output "web_site" {
  description = "The web application (nginx on the frontend), open it in the browser"
  value       = "http://localhost:${var.vms[local.frontend].app_port}/"
}
