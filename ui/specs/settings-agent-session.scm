(test "Liton — an agent's page in Settings' People opens the session behind each thread it answered in"
  (setup
    (initial-location "/ui/index.html"))
  (steps
    (stub-http "manifest" :url "/liton/v1/manifest" :status 200 :body "{\"protocol\":1,\"daemon\":{\"id\":\"liton\",\"name\":\"liton\"},\"providers\":[{\"capabilities\":[{\"name\":\"chat\",\"version\":1},{\"name\":\"workspaces\",\"version\":1}],\"id\":\"mock\",\"name\":\"Mock\"},{\"capabilities\":[{\"name\":\"rooms\",\"version\":1}],\"id\":\"rooms\",\"name\":\"Rooms\"},{\"capabilities\":[{\"name\":\"people\",\"version\":1}],\"id\":\"people\",\"name\":\"People\"}],\"transformers\":[],\"topics\":[]}")
    (run-effect 1)
    (stub-http "poll" :url "/liton/v1/poll" :status 200 :body "{\"topics\":[]}")
    (run-effect 2)
    (click (role button :name "Settings"))
    (click (role button :name "People"))
    ; The poll on its way, asked before People showed.
    (stub-http "poll" :url "/liton/v1/poll" :status 200 :body "{\"topics\":[]}")
    (run-effect 3)
    (stub-http "poll" :url "/liton/v1/poll" :status 200 :body "{\"topics\":[{\"capability\":\"chat.v1\",\"topic\":\"sessions\",\"cursor\":\"c1\",\"events\":[]},{\"capability\":\"people.v1\",\"topic\":\"people\",\"cursor\":\"p1\",\"events\":[{\"People\":{\"people\":[{\"id\":\"dd\",\"name\":\"Dana\",\"role\":\"staff\",\"agent\":false,\"owner\":false,\"passkeys\":0,\"devices\":1},{\"id\":\"bot\",\"name\":\"Scout\",\"role\":\"agent\",\"agent\":true,\"owner\":false,\"passkeys\":0,\"devices\":0}],\"invites\":[],\"roles\":[\"staff\",\"agent\"],\"agents\":[{\"person\":\"bot\",\"answers\":{\"workspace\":\"w1\",\"agent\":\"claude\",\"model\":\"\",\"instructions\":\"\"},\"paused\":false,\"approver\":\"\",\"threads\":[{\"room_id\":\"dispatch\",\"root\":\"m1\",\"session_id\":\"s7\"}],\"can\":[]}]}}]},{\"capability\":\"rooms.v1\",\"topic\":\"rooms\",\"cursor\":\"r1\",\"events\":[{\"Rooms\":[{\"id\":\"dispatch\",\"provider\":\"rooms\",\"name\":\"dispatch\",\"kind\":\"Channel\",\"private\":false,\"archived\":false,\"joined\":true,\"unread\":\"Unknown\",\"links\":[]}]}]},{\"capability\":\"workspaces.v1\",\"topic\":\"list\",\"cursor\":\"l1\",\"events\":[{\"Listed\":{\"projects\":[{\"directory\":\"/src/app\",\"id\":\"p1\",\"name\":\"app\",\"provider\":\"mock\"}],\"workspaces\":[{\"branch\":{\"Branch\":\"main\"},\"changes\":\"Uncounted\",\"directory\":\"/src/app\",\"dirty\":false,\"id\":\"w1\",\"kind\":\"Checkout\",\"labels\":[],\"name\":\"main\",\"pinned\":false,\"project_id\":\"p1\",\"provider\":\"mock\",\"session_ids\":[],\"state\":\"Idle\"}]}}]},{\"capability\":\"chat.v1\",\"topic\":\"agents\",\"cursor\":\"a1\",\"events\":[{\"Agents\":[{\"agent\":\"claude\",\"provider\":\"mock\"},{\"agent\":\"codex\",\"provider\":\"mock\"}]}]}]}")
    (run-effect 4)
    (expect-visible (role button :name "Add agent"))
    (click (role button :name "Open Scout"))
    (expect-visible (text "A thread in #dispatch"))
    (expect-text (test-id "agent-can") "Only reply in its rooms: its role allows no tools.")
    (click (role button :name "Open session"))
    ; Settings closes on the chat behind the thread.
    (expect-absent (role button :name "Add agent"))
  )
)
