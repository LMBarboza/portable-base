{
  programs.git = {
    enable = true;
    settings = {
      user.name = "LMBarboza";
      user.email = "leon.uchoa@gmail.com";
      init.defaultBranch = "main";
      # The portable HOME has no ~/.ssh/config or known_hosts: ignore host ssh
      # config and accept new host keys on first contact. Keys come from the
      # SSH agent (forwarded with ssh -A, or the desktop agent locally).
      core.sshCommand = "ssh -F /dev/null -o StrictHostKeyChecking=accept-new";
      # Port 22 is blocked on some networks (and -F /dev/null rules out a Host
      # alias), so route GitHub SSH through ssh.github.com:443. HTTPS remotes
      # are left alone and authenticate with the gh token.
      url."ssh://git@ssh.github.com:443/".insteadOf = [
        "git@github.com:"
        "ssh://git@github.com/"
      ];
    };
  };
}
