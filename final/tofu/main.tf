locals {
  ps       = ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-Command"]
  frontend = one([for name, vm in var.vms : name if vm.role == "frontend"])

  # MAC in VirtualBox format (no colons)
  mac_vbox     = { for name, vm in var.vms : name => upper(replace(vm.mac, ":", "")) }
  mac_nat_vbox = { for name, vm in var.vms : name => upper(replace(vm.mac_nat, ":", "")) }

  # Internal network between the VMs, e.g. 10.10.10.0/24 -> prefix 24
  prefix = split("/", var.internal_subnet)[1]
}

# 1. SSH key: my PC and the frontend (Ansible control node) use it to log in to the VMs
resource "tls_private_key" "ssh" {
  algorithm = "ED25519"
}

resource "local_sensitive_file" "ssh_private_key" {
  content         = tls_private_key.ssh.private_key_openssh
  filename        = "${path.module}/.generated/sis5_ed25519"
  file_permission = "0600"
}

# VBoxManage reads the user password from this file (so it is not shown in logs)
resource "local_sensitive_file" "password" {
  content  = var.vm_password
  filename = "${path.module}/.generated/vm-password"
}

# 2a. install_mode = iso: Ubuntu autoinstall config (user, SSH server, my key, network, sudo)
resource "local_file" "user_data" {
  for_each = var.vms

  filename = "${path.module}/.generated/user-data-${each.key}"
  content = templatefile("${path.module}/templates/user-data.tftpl", {
    mac     = lower(each.value.mac)
    mac_nat = lower(each.value.mac_nat)
    ip      = each.value.ip
    prefix  = local.prefix
    intnet  = var.internal_network
    user    = var.vm_user
    pubkey  = trimspace(tls_private_key.ssh.public_key_openssh)
  })
}

# 2b. install_mode = image: cloud-init "cidata" files (hostname, SSH key, sudo, network)
resource "local_file" "cidata_user_data" {
  for_each = var.vms
  filename = "${path.module}/.generated/cidata-${each.key}/user-data"
  content = templatefile("${path.module}/templates/cidata-user-data.tftpl", {
    hostname = each.key
    user     = var.vm_user
    pubkey   = trimspace(tls_private_key.ssh.public_key_openssh)
  })
}

resource "local_file" "cidata_network" {
  for_each = var.vms
  filename = "${path.module}/.generated/cidata-${each.key}/network-config"
  content = templatefile("${path.module}/templates/cidata-network-config.tftpl", {
    mac     = lower(each.value.mac)
    mac_nat = lower(each.value.mac_nat)
    ip      = each.value.ip
    prefix  = local.prefix
    intnet  = var.internal_network
  })
}

resource "local_file" "cidata_meta_data" {
  for_each = var.vms
  filename = "${path.module}/.generated/cidata-${each.key}/meta-data"
  # a new instance-id tells cloud-init "this is a new machine, run the first-boot setup"
  content = "instance-id: ${each.key}-${substr(sha1("${local_file.cidata_user_data[each.key].content}${local_file.cidata_network[each.key].content}"), 0, 12)}\nlocal-hostname: ${each.key}\n"
}

# 3. The VM itself: VBoxManage creates it and installs Ubuntu (iso) or clones the base image (image)
resource "terraform_data" "vm" {
  for_each = var.vms

  # any change here = VM is deleted and created again
  triggers_replace = {
    config = each.value
    mode   = var.install_mode
    setup  = var.install_mode == "iso" ? local_file.user_data[each.key].content : local_file.cidata_meta_data[each.key].content
    source = var.install_mode == "iso" ? var.iso_path : var.base_image
  }

  # destroy-time provisioners can only use self, so we keep what they need here
  input = {
    name       = each.key
    vboxmanage = var.vboxmanage
    folder     = var.vm_folder
  }

  provisioner "local-exec" {
    interpreter = local.ps
    command = join(" ", concat([
      "& '${path.module}/scripts/create-vm.ps1'",
      "-VBoxManage '${var.vboxmanage}' -Name '${each.key}' -Folder '${var.vm_folder}' -Iso '${var.iso_path}'",
      "-Cpus ${each.value.cpus} -Memory ${each.value.memory} -Disk ${each.value.disk}",
      "-IntNet '${var.internal_network}' -Mac '${local.mac_vbox[each.key]}' -MacNat '${local.mac_nat_vbox[each.key]}' -AppPort ${each.value.app_port} -SshPort ${each.value.ssh_port}",
      "-User '${var.vm_user}' -PasswordFile '${abspath(local_sensitive_file.password.filename)}'",
      "-UserData '${abspath(local_file.user_data[each.key].filename)}'",
      ], var.install_mode == "image" ? [
      "-BaseImage '${var.base_image}' -CidataDir '${abspath(dirname(local_file.cidata_network[each.key].filename))}'",
    ] : []))
  }

  provisioner "local-exec" {
    when        = destroy
    interpreter = ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-Command"]
    command     = "& '${path.module}/scripts/destroy-vm.ps1' -VBoxManage '${self.input.vboxmanage}' -Name '${self.input.name}' -Folder '${self.input.folder}'"
  }
}

# 4. Wait until Ubuntu is installed / cloned, booted and SSH with my key works
resource "terraform_data" "wait_ssh" {
  for_each = var.vms

  triggers_replace = terraform_data.vm[each.key].id

  provisioner "local-exec" {
    interpreter = local.ps
    command     = "& '${path.module}/scripts/wait-ssh.ps1' -Port ${each.value.ssh_port} -User '${var.vm_user}' -Key '${abspath(local_sensitive_file.ssh_private_key.filename)}' -TimeoutMinutes ${var.install_mode == "iso" ? 90 : 20}"
  }
}

# 5. Ansible inventory: fixed IPs in the internal network
resource "local_file" "inventory" {
  filename = "${path.module}/.generated/inventory.ini"
  content = templatefile("${path.module}/templates/inventory.tftpl", {
    vms      = var.vms
    frontend = local.frontend
    user     = var.vm_user
    intnet   = var.internal_network
    subnet   = var.internal_subnet
  })
}

# 6. Copy the playbook to the frontend (control node) and run it there
resource "terraform_data" "ansible" {
  count = var.run_ansible ? 1 : 0

  triggers_replace = {
    vms       = [for k, v in terraform_data.vm : v.id]
    inventory = local_file.inventory.content
    wait      = join(",", [for k, v in terraform_data.wait_ssh : v.id])
    playbooks = sha1(join("", [for f in fileset("${path.module}/../ansible", "**") : filesha1("${path.module}/../ansible/${f}")]))
  }

  provisioner "local-exec" {
    interpreter = local.ps
    command     = "& '${path.module}/scripts/run-ansible.ps1' -Port ${var.vms[local.frontend].ssh_port} -User '${var.vm_user}' -Key '${abspath(local_sensitive_file.ssh_private_key.filename)}' -AnsibleDir '${abspath("${path.module}/../ansible")}' -Inventory '${abspath(local_file.inventory.filename)}'"
  }
}
