(test "Liton — Settings' People, on a box whose provider lists no workspace yet, says so where Add agent's Workspace would be and opens a folder as one, whose agent and models it then offers"
  (setup
    (initial-location "/ui/index.html"))
  (steps
    (stub-http "manifest" :url "/liton/v1/manifest" :status 200 :body "{\"protocol\":1,\"daemon\":{\"id\":\"liton\",\"name\":\"liton\"},\"providers\":[{\"capabilities\":[{\"name\":\"chat\",\"version\":1},{\"name\":\"workspaces\",\"version\":1}],\"id\":\"paseo\",\"name\":\"Paseo\"},{\"capabilities\":[{\"name\":\"rooms\",\"version\":1}],\"id\":\"rooms\",\"name\":\"Rooms\"},{\"capabilities\":[{\"name\":\"people\",\"version\":1}],\"id\":\"people\",\"name\":\"People\"}],\"transformers\":[],\"topics\":[]}")
    (run-effect 1)
    (stub-http "poll" :url "/liton/v1/poll" :status 200 :body "{\"topics\":[]}")
    (run-effect 2)
    (click (role button :name "Settings"))
    (click (role button :name "People"))
    ; The poll on its way, asked before People showed.
    (stub-http "poll" :url "/liton/v1/poll" :status 200 :body "{\"topics\":[]}")
    (run-effect 3)
    ; A fresh Paseo: its agents and their models, but no project or workspace.
    (stub-http "poll" :url "/liton/v1/poll" :status 200 :body "{\"topics\":[{\"capability\":\"chat.v1\",\"topic\":\"sessions\",\"cursor\":\"c1\",\"events\":[]},{\"capability\":\"people.v1\",\"topic\":\"people\",\"cursor\":\"p1\",\"events\":[{\"People\":{\"people\":[],\"invites\":[],\"roles\":[\"staff\",\"agent\"],\"agents\":[]}}]},{\"capability\":\"rooms.v1\",\"topic\":\"rooms\",\"cursor\":\"r1\",\"events\":[{\"Rooms\":[]}]},{\"capability\":\"workspaces.v1\",\"topic\":\"list\",\"cursor\":\"l1\",\"events\":[{\"Listed\":{\"projects\":[],\"workspaces\":[]}}]},{\"capability\":\"chat.v1\",\"topic\":\"agents\",\"cursor\":\"a1\",\"events\":[{\"Agents\":[{\"agent\":\"claude\",\"provider\":\"paseo\",\"models\":[{\"id\":\"claude-opus-5-5\",\"label\":\"Opus 5.5\",\"default\":true,\"thinking\":[]}]}]}]}]}")
    (run-effect 4)
    (click (role button :name "Add agent"))
    ; No Workspace dropdown with nothing to pick: the folder to open instead.
    (expect-absent (label "Workspace"))
    (click (role button :name "Open folder"))
    (expect-text (test-id "agent-failed") "Name the folder on the box to open.")
    (fill (label "Folder to open") "/srv/office")
    (click (role button :name "Open folder"))
    ; Shown opening before the daemon answers.
    (expect-visible (role button :name "Opening…"))
    (stub-http "opened" :url "/liton/v1/call" :status 200 :body "{\"Ok\":{\"Created\":{\"workspace_id\":\"wks_0123456789abcdef\"}}}")
    (run-effect 5)
    (expect-pending-effects 1)
    (stub-http "poll" :url "/liton/v1/poll" :status 200 :body "{\"topics\":[{\"capability\":\"chat.v1\",\"topic\":\"sessions\",\"cursor\":\"c1\",\"events\":[]},{\"capability\":\"people.v1\",\"topic\":\"people\",\"cursor\":\"p1\",\"events\":[]},{\"capability\":\"rooms.v1\",\"topic\":\"rooms\",\"cursor\":\"r1\",\"events\":[]},{\"capability\":\"workspaces.v1\",\"topic\":\"list\",\"cursor\":\"l2\",\"events\":[{\"Listed\":{\"projects\":[{\"directory\":\"/srv/office\",\"id\":\"office\",\"name\":\"office\",\"provider\":\"paseo\"}],\"workspaces\":[{\"branch\":{\"Branch\":\"main\"},\"changes\":\"Uncounted\",\"directory\":\"/srv/office\",\"dirty\":false,\"id\":\"wks_0123456789abcdef\",\"kind\":\"Checkout\",\"labels\":[],\"name\":\"office\",\"pinned\":false,\"project_id\":\"office\",\"provider\":\"paseo\",\"session_ids\":[],\"state\":\"Idle\"}]}}]},{\"capability\":\"chat.v1\",\"topic\":\"agents\",\"cursor\":\"a1\",\"events\":[]}]}")
    (run-effect 6)
    ; The workspace opened, picked, and what its provider offers with it.
    (expect-value (label "Workspace") "wks_0123456789abcdef")
    (expect-value (label "Agent") "claude")
    (select-option (label "Model") "claude-opus-5-5")
    (expect-value (label "Model") "claude-opus-5-5")
    (expect-absent (label "Folder to open"))
  )
)
