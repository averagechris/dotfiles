let
  systems-keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDOiCjIMganzY45qiHFEO2NqkXz2mWsSEmq3zIoRJsiA root@nixos" # nixos-thelio
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAy30vzaxmqc08+NcYYA7LflDqoZNdRoyVXVJ2H9p2Xp root@xps-nixos" # nixos-xps
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBNAyh1GNkiHi8eButk+acXT8E4LiKaLWq0jmJmQjwsk root@trap"
  ];

  trainwreck-key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICxXGUQ9Ey9/ndUJgr8ClI3PcnWYNnaY4kUMyHRrsYma root@trainwreck";
  suremac-key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILz1u19VoCC/jj2lL34CmHwKAtIGt2clyMbZU8Cz4q14 chris.cummings@sureapp.com";
  # Post-quantum (ML-KEM-768 + X25519 hybrid) identity for suremac. The private
  # half lives at ~/.config/age/suremac-pq.key. Pilot: see docs/agenix.md.
  # age refuses to mix this with ssh-ed25519 recipients in one file.
  suremac-pq-key = "age1pq1p2mr2t34rykyns6kjv7praavvc9pxgqg9y3ccmgeg4smrvflnvqcmgpysg3q3vxtvkme6qxyp6fe5qcsvgtqvdysc7wggwpt8lstvj8mp5xjwm2tu2tdzusq3he845ng5vf4xv7jcx55z5pq8n5kulqztfdtsayxxjqnlmxq8y2s97fej2z90prmafzxnqack4xqqvz94hd5rwu0mqyzj5nslx5syr3tjyyhp3zyftpledtg4wu9ku2y4drsw00wtquqgv559z6rx62cptptst5taqfk46fxqk3s7mk3kmmtv3ky6v5dm89ulnv3sr3k54crwupzwxy8zfm5r6s9jvlynxxywq4wkssmw72jnd2tx253rl6x5chfgnpen0zvr7rrnz3r9x54h35cnjeqszzyx75x9prng3k4xmsmep0mg7alaeu6ukx4y8dcv4vkm37phlrwzymrjvvsh7x0sn9utxua67f0dv34maf4wdug5f88k08zqpgwd4zfk4f8fwqvyzmnghz6fguykf2saldtpzrk28m50wcdr5kvz9u2lyhnf9pg2ca4fw86f7uuk7zyy5eqw0g0rwm2rdkxrfx2jx62cyrmnf2ygaz9cjg0q3edeuvf65fy3h45qt0cvjzuhs5ze3qynrcuven48z6ej39a6stt4p6npujrz29fnpmjrf5pj2vhw7mzppdrq94np9l5ga6qwv2l2je5wsrhs02hdnsf7pwaqptj9apz0empxkafvu5g92vdgzdc4x56pfs3jhvzx447pwsrkq3lh7vphkw59c6d4qnlsvvl53ssnjqmnqnr53juqqzmcsyzr3vx5dvztertwv62jp7wcz0t209vy7pud5lrr7jmyp2mj2r92uda4hzp3khcfa7yesc3utyshjj6ype8svymy5ltzz24l95pfa7wrccg8nsu8qxryart9x50cfw0zxxzzgmkw5grk3fcq65hztxxnaec87mj2gh70307vag0exszt06uujcng9slw6e3gqka0f3sd3f4plu28dacxuuhrsh7rcuzflvh0c5udtw8ks75u8z4xyq57f5npzqsxczrpdndykm5emrj0ecvw8mvycg4pv97twjq3jkpsw7xgdltplza92w2zg4m4j5yx4uh8yz2kv3mnspmvude5cw0n5ttx0fudstvyc8yxujtlvaxfh3jh0krgqqvmxtfqzcycaqvf7grarl595gyvhc0k6n2v6qgpqxf0455damfzk72vp0w8vwf9tmpsuvkx7u5838p26g3d2e9gspq8y8qgc5mer9tfwzppnp6c74zczt6waxu3v4z730d4zykvz36y4nqd82s0fayg4kagee0g8g66xwzkttnynnp42yrh0qjqq32ct9v0eas276q9ppspkz7cvq9rx99rmq4xd09zpt5zfxgcdnhxt8kvsq2sduaj26xs6mxfdumsr0fwm7rhg3x9ga6he59mnqpc9eeqwwk2qq7qgs98ujalnchep2xzsnwxes3q3cxvfsqh59ganzr4k2xp8eq030ttv6769svzndfgw56sex9qe3435kr809270fcsqquhxfu6gvrrajvwzt2ukm8fldlrwhdpzt6fgzzrvtezz4x0kazt25f8xjlmea35rwyyl3nhlzwvwffweah35fmrn2y79f9dumj5fzmapfx7sytml560z6fxruy4jz7rqap4v52q2qqd33p5alletwpg9n0r723l9e66qc9hlqpyzh3kyu6fznycrzs7lcmwss383v3dvr7sdvndkp2uc680phpsgdntfnx0gf37amv6mnm257hkg46m98qkfphjunlvlkv9tr6dt8086068s90jhe3wke65hx9a8yvear084t4dzlu2m76mc9j2lw69rfh8z5czpy9d5d3sd4qkvqwf4ht27u0fcf60yly";
  tater-key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBq8+MKDCaI81h80Q0xqch/jnJLaScTjpy0/LfpNQerv root@tater";

  trainwreck-keys = [trainwreck-key];

  # All keys that should have access to shared secrets (openrouter, etc.)
  all-keys = systems-keys ++ trainwreck-keys ++ [suremac-key tater-key];
in {
  # Shared secrets (accessible from all machines)

  # OpenRouter API keys, split by account scope. The work key is readable
  # only by suremac; the personal key covers every other machine.
  "openrouter-api-key-work.age".publicKeys = [suremac-key];
  "openrouter-api-key-personal.age".publicKeys =
    systems-keys ++ trainwreck-keys ++ [tater-key];
  "granola-token.age".publicKeys = [suremac-key];
  "explabs-admin-api-key.age".publicKeys = [suremac-key];
  "explabs-inference-api-key.age".publicKeys = [suremac-key];
  "opencode-sure-stack-context.age".publicKeys = [suremac-key];

  # T3 Code custom voice transcription dictionary for work-internal jargon
  # (JSON array of {"term": "...", "aliases": [...]} entries merged into
  # ~/.t3/userdata/client-settings.json during Home Manager activation).
  # Post-quantum canary: the first secret moved to suremac's PQ identity.
  "t3code-speech-words-work.age".publicKeys = [suremac-pq-key];

  # Kubeconfig fragment for the Sure EKS clusters reachable directly via AWS SSO
  # (endpoints, CA data, aws eks get-token exec users). Merged into KUBECONFIG
  # after ~/.kube/config, which StrongDM keeps writing for production.
  # Regenerate with `render-eks-kubeconfig` and paste into `agenix -e`.
  "suremac-kubeconfig-eks.age".publicKeys = [suremac-key];

  # Retain the independent Cachix credential for rotation, not host deployment.
  "cachix-auth-token.age".publicKeys = systems-keys ++ [suremac-key];

  # ZeroClaw household assistant environment file (systemd EnvironmentFile):
  # BOT_TOKEN, KAGI_API_KEY, TG_OWNER_ID, TG_PARTNER_ID, TG_HOUSEHOLD_CHAT_ID.
  # The Telegram IDs live here so this public repo carries only placeholders.
  "thorny/zeroclaw-env.age".publicKeys = systems-keys ++ [suremac-key];
}
