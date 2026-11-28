-module(avenize_session_registry_tests).
-include_lib("eunit/include/eunit.hrl").

session_registry_lifecycle_test() ->
    {ok, Registry} = avenize_session_registry:start_link(),
    try
        SessionPid = spawn(fun wait_forever/0),
        ?assertEqual(0, avenize_session_registry:count()),
        ?assertEqual(ok, avenize_session_registry:register_session(<<"session-a">>, SessionPid)),
        ?assertEqual({ok, SessionPid}, avenize_session_registry:lookup(<<"session-a">>)),
        ?assertEqual(1, avenize_session_registry:count()),
        ?assertEqual(
            {error, session_already_registered},
            avenize_session_registry:register_session(<<"session-a">>, self())
        ),
        ?assertEqual(ok, avenize_session_registry:unregister_session(<<"session-a">>)),
        ?assertEqual(not_found, avenize_session_registry:lookup(<<"session-a">>)),
        ?assertEqual(0, avenize_session_registry:count()),
        ?assertEqual(not_found, avenize_session_registry:unregister_session(<<"session-a">>)),
        exit(SessionPid, kill),
        ok
    after
        gen_server:stop(Registry)
    end.

dead_process_is_removed_automatically_test() ->
    {ok, Registry} = avenize_session_registry:start_link(),
    try
        SessionPid = spawn(fun wait_forever/0),
        ok = avenize_session_registry:register_session(<<"session-b">>, SessionPid),
        exit(SessionPid, kill),
        ?assertEqual(ok, wait_until_empty(20)),
        ?assertEqual(not_found, avenize_session_registry:lookup(<<"session-b">>))
    after
        gen_server:stop(Registry)
    end.

invalid_session_values_are_rejected_test() ->
    {ok, Registry} = avenize_session_registry:start_link(),
    try
        ?assertEqual({error, invalid_session}, avenize_session_registry:register_session(<<>>, self())),
        ?assertEqual({error, invalid_session}, avenize_session_registry:register_session(<<"ok">>, not_a_pid)),
        ?assertEqual({error, invalid_session}, avenize_session_registry:lookup(not_binary))
    after
        gen_server:stop(Registry)
    end.

wait_forever() ->
    receive
        stop -> ok
    end.

wait_until_empty(0) ->
    timeout;
wait_until_empty(Attempts) ->
    case avenize_session_registry:count() of
        0 -> ok;
        _ ->
            timer:sleep(10),
            wait_until_empty(Attempts - 1)
    end.
