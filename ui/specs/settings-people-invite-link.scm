(test "Liton — Settings' People shows an invite's whole link, at the box's address, and Copy says Copied at once"
  (setup
    (initial-location "/ui/index.html"))
  (steps
    (stub-http "manifest" :url "/liton/v1/manifest" :status 200 :body "{\"protocol\":1,\"daemon\":{\"id\":\"liton\",\"name\":\"liton\"},\"providers\":[{\"capabilities\":[{\"name\":\"people\",\"version\":1}],\"id\":\"people\",\"name\":\"People\"}],\"transformers\":[],\"topics\":[],\"address\":\"https://box.example.ts.net\"}")
    (run-effect 1)
    (stub-http "poll" :url "/liton/v1/poll" :status 200 :body "{\"topics\":[]}")
    (run-effect 2)
    (click (role button :name "Settings"))
    (click (role button :name "People"))
    (stub-http "poll" :url "/liton/v1/poll" :status 200 :body "{\"topics\":[{\"capability\":\"people.v1\",\"topic\":\"people\",\"cursor\":\"p1\",\"events\":[{\"People\":{\"people\":[{\"id\":\"dd\",\"name\":\"Dana\",\"role\":\"staff\",\"agent\":false,\"owner\":false,\"passkeys\":0,\"devices\":1}],\"invites\":[],\"roles\":[\"staff\",\"admin\"],\"agents\":[]}}]}]}")
    (run-effect 3)
    (fill (label "Who the invite is for") "Eli")
    (click (role button :name "staff"))
    (click (role button :name "Make the invite link"))
    (stub-http "invite" :url "/liton/v1/call" :status 200 :body "{\"Ok\":{\"Invited\":{\"id\":\"i1\",\"secret\":\"s3\"}}}")
    (run-effect 4)
    (expect-text (test-id "invite-link") "https://box.example.ts.net/ui/index.html#invite=s3")
    (click (role button :name "Copy the invite link"))
    ; Copied before the clipboard answers.
    (expect-text (role button :name "Copy the invite link") "Copied")
  )
)
