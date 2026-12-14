defmodule MainProxy.Test.Endpoint do
  use Phoenix.Endpoint, otp_app: :main_proxy

  socket("/socket", MainProxy.Test.UserSocket, websocket: true)

  plug(MainProxy.Test.Router)
end
