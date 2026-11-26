-module(avenize_beam_sup).
-behaviour(supervisor).

-export([start_link/0, init/1]).

start_link() ->
    supervisor:start_link({local, ?MODULE}, ?MODULE, []).

init([]) ->
    Children = [
        #{
            id => avenize_session_registry,
            start => {avenize_session_registry, start_link, []},
            restart => permanent,
            shutdown => 5000,
            type => worker,
            modules => [avenize_session_registry]
        },
        #{
            id => avenize_health_http,
            start => {avenize_health_http, start_link, []},
            restart => permanent,
            shutdown => 5000,
            type => worker,
            modules => [avenize_health_http]
        }
    ],
    {ok, {{one_for_one, 5, 10}, Children}}.
