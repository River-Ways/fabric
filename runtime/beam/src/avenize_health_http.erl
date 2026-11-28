-module(avenize_health_http).
-behaviour(gen_server).

-export([start_link/0]).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2, terminate/2, code_change/3]).

start_link() ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).

init([]) ->
    process_flag(trap_exit, true),
    Port = configured_port(),
    Options = [binary, {packet, raw}, {active, false}, {reuseaddr, true}, {backlog, 128}],
    case gen_tcp:listen(Port, Options) of
        {ok, ListenSocket} ->
            Acceptor = spawn_link(fun() -> accept_loop(ListenSocket) end),
            {ok, #{listen_socket => ListenSocket, acceptor => Acceptor}};
        {error, Reason} ->
            {stop, {listen_failed, Reason}}
    end.

handle_call(_Request, _From, State) ->
    {reply, {error, unsupported_request}, State}.

handle_cast(_Message, State) ->
    {noreply, State}.

handle_info({'EXIT', Acceptor, _Reason}, #{acceptor := Acceptor, listen_socket := ListenSocket} = State) ->
    NewAcceptor = spawn_link(fun() -> accept_loop(ListenSocket) end),
    {noreply, State#{acceptor := NewAcceptor}};
handle_info(_Message, State) ->
    {noreply, State}.

terminate(_Reason, #{listen_socket := ListenSocket}) ->
    _ = gen_tcp:close(ListenSocket),
    ok.

code_change(_OldVersion, State, _Extra) ->
    {ok, State}.

configured_port() ->
    case os:getenv("PORT") of
        false -> 8080;
        Value ->
            case string:to_integer(Value) of
                {Port, []} when Port > 0, Port < 65536 -> Port;
                _ -> 8080
            end
    end.

accept_loop(ListenSocket) ->
    case gen_tcp:accept(ListenSocket, 1000) of
        {ok, Socket} ->
            % Health traffic is low-volume. Serve one bounded request at a time
            % rather than spawning an unbounded process per connection.
            _ = serve(Socket),
            accept_loop(ListenSocket);
        {error, timeout} ->
            accept_loop(ListenSocket);
        {error, closed} ->
            ok;
        {error, _Reason} ->
            timer:sleep(100),
            accept_loop(ListenSocket)
    end.

serve(Socket) ->
    Response = case gen_tcp:recv(Socket, 0, 1000) of
        {ok, Request} -> response_for(Request);
        _ -> http_response("400 Bad Request", <<"{\"status\":\"bad_request\"}">>)
    end,
    _ = gen_tcp:send(Socket, Response),
    _ = gen_tcp:close(Socket),
    ok.

response_for(Request) ->
    case binary:split(Request, <<"\r\n">>, []) of
        [RequestLine | _] ->
            case binary:split(RequestLine, <<" ">>, [global]) of
                [<<"GET">>, <<"/healthz">>, _Version] ->
                    Sessions = avenize_session_registry:count(),
                    Body = iolist_to_binary(io_lib:format("{\"status\":\"ok\",\"sessions\":~B}", [Sessions])),
                    http_response("200 OK", Body);
                [<<"GET">>, <<"/readyz">>, _Version] ->
                    http_response("200 OK", <<"{\"status\":\"ready\"}">>);
                _ ->
                    http_response("404 Not Found", <<"{\"status\":\"not_found\"}">>)
            end;
        [] ->
            http_response("400 Bad Request", <<"{\"status\":\"bad_request\"}">>)
    end.

http_response(Status, Body) ->
    Header = io_lib:format(
        "HTTP/1.1 ~s\r\nContent-Type: application/json\r\nContent-Length: ~B\r\nConnection: close\r\nCache-Control: no-store\r\n\r\n",
        [Status, byte_size(Body)]
    ),
    iolist_to_binary([Header, Body]).
