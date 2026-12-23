# Shared helpers: SSH from Windows to the VMs.

# Windows OpenSSH refuses a private key that other users can read,
# so only the current user gets access to the key file. Full access (F), not only
# read: OpenTofu must be able to delete / rewrite the file on destroy and apply.
function Protect-Key([string]$Key) {
    icacls $Key /inheritance:r /grant:r "$($env:USERNAME):(F)" | Out-Null
}

function Get-SshOptions([string]$Key) {
    @('-i', $Key, '-o', 'StrictHostKeyChecking=no', '-o', 'UserKnownHostsFile=NUL',
      '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=5', '-o', 'LogLevel=ERROR')
}

# SSH to a VM from the laptop: through the NAT card port forwarding
# 127.0.0.1:<SshPort> -> VM:22. Does not depend on Wi-Fi at all.
function Get-SshArgs([string]$Key, [int]$Port) {
    (Get-SshOptions $Key) + @('-p', "$Port")
}
