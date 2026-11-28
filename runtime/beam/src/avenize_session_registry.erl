-module(avenize_session_registry).
-behaviour(gen_server).

-export([
    start_link/0,
    register_session/2,
    unregister_session/1,
    lookup/1,
    count/0
]).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2, terminate/2, code_change/3]).

-define(TABLE, avenize_beam_sessions).

-record(state, {
    by_session = #{} :: map(),
    by_monitor = #{} :: map()
}).

start_link() ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).

register_session(SessionId, Pid)
        when is_binary(SessionId), byte_size(SessionId) > 0,
             byte_size(SessionId) =< 256, is_pid(Pid) ->
    gen_server:call(?MODULE, {register, SessionId, Pid});
register_session(_SessionId, _Pid) ->
    {error, invalid_session}.

unregister_session(SessionId) when is_binary(SessionId) ->
    gen_server:call(?MODULE, {unregister, SessionId});
unregister_session(_SessionId) ->
    {error, invalid_session}.

lookup(SessionId) when is_binary(SessionId) ->
    gen_server:call(?MODULE, {lookup, SessionId});
lookup(_SessionId) ->
    {error, invalid_session}.

count() ->
    gen_server:call(?MODULE, count).

init([]) ->
    _ = ets:new(?TABLE, [named_table, protected, set, {read_concurrency, true}]),
    {ok, #state{}}.

handle_call({register, SessionId, Pid}, _From, State) ->
    case ets:lookup(?TABLE, SessionId) of
        [] ->
            Ref = erlang:monitor(process, Pid),
            true = ets:insert(?TABLE, {SessionId, Pid}),
            BySession = maps:put(SessionId, Ref, State#state.by_session),
            ByMonitor = maps:put(Ref, SessionId, State#state.by_monitor),
            {reply, ok, State#state{by_session = BySession, by_monitor = ByMonitor}};
        [{SessionId, Pid}] ->
            {reply, ok, State};
        [{SessionId, _OtherPid}] ->
            {reply, {error, session_already_registered}, State}
    end;
handle_call({unregister, SessionId}, _From, State) ->
    case ets:lookup(?TABLE, SessionId) of
        [] ->
            {reply, not_found, State};
        [{SessionId, _Pid}] ->
            true = ets:delete(?TABLE, SessionId),
            Ref = maps:get(SessionId, State#state.by_session),
            _ = erlang:demonitor(Ref, [flush]),
            BySession = maps:remove(SessionId, State#state.by_session),
            ByMonitor = maps:remove(Ref, State#state.by_monitor),
            {reply, ok, State#state{by_session = BySession, by_monitor = ByMonitor}}
    end;
handle_call({lookup, SessionId}, _From, State) ->
    Reply = case ets:lookup(?TABLE, SessionId) of
        [{SessionId, Pid}] -> {ok, Pid};
        [] -> not_found
    end,
    {reply, Reply, State};
handle_call(count, _From, State) ->
    {reply, ets:info(?TABLE, size), State};
handle_call(_Request, _From, State) ->
    {reply, {error, unsupported_request}, State}.

handle_cast(_Message, State) ->
    {noreply, State}.

handle_info({'DOWN', Ref, process, _Pid, _Reason}, State) ->
    case maps:take(Ref, State#state.by_monitor) of
        {SessionId, ByMonitor} ->
            true = ets:delete(?TABLE, SessionId),
            BySession = maps:remove(SessionId, State#state.by_session),
            {noreply, State#state{by_session = BySession, by_monitor = ByMonitor}};
        error ->
            {noreply, State}
    end;
handle_info(_Message, State) ->
    {noreply, State}.

terminate(_Reason, State) ->
    maps:foreach(fun(_SessionId, Ref) -> erlang:demonitor(Ref, [flush]) end,
                 State#state.by_session),
    ok.

code_change(_OldVersion, State, _Extra) ->
    {ok, State}.
