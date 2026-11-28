FROM erlang:28-alpine AS build

RUN apk add --no-cache rebar3
WORKDIR /app
COPY rebar.config ./
COPY src ./src
COPY test ./test
RUN rebar3 compile && rebar3 eunit

FROM erlang:28-alpine
WORKDIR /app
COPY --from=build /app/_build/default/lib/avenize_beam/ebin ./ebin
ENV PORT=8080
EXPOSE 8080
USER 10001
CMD ["erl", "-noshell", "-pa", "/app/ebin", "-eval", "application:ensure_all_started(avenize_beam), receive stop -> ok end."]
