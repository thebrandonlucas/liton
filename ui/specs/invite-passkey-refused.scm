(test "Liton — a passkey the daemon refuses says why, as the daemon does, and can be made again"
  (setup
    (initial-location "/ui/index.html#invite=8f9d8d876406214368a07e758eabcb58"))
  (steps
    (stub-http "manifest" :url "/liton/v1/manifest" :status 401 :body "this device isn't paired with the daemon")
    (run-effect 1)
    (stub-http "join" :url "/liton/v1/invite" :status 200 :body "{\"challenge\":\"c1\",\"invite\":{\"name\":\"Dana\",\"role\":\"staff\"}}")
    (run-effect 3)
    (click (role button :name "Make a passkey"))
    (expect-visible (role button :name "Making a passkey…"))
    (answer-port 4 reply "\"{}\"")
    (stub-http "finish" :url "/liton/v1/passkeys/register/finish" :status 400 :body "this kind of passkey (COSE algorithm -65535) isn't one liton takes: ES256, Ed25519, or RS256 of 2048 to 4096 bits")
    (run-effect 5)
    (expect-text (test-id "passkey-failed") "The daemon refused this passkey: this kind of passkey (COSE algorithm -65535) isn't one liton takes: ES256, Ed25519, or RS256 of 2048 to 4096 bits.")
    (expect-visible (text "Join as Dana"))
    (expect-visible (role button :name "Make a passkey"))
  )
)
