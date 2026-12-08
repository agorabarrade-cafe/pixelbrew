FROM elixir:1.19
WORKDIR /app
ARG MIX_ENV=prod
ENV MIX_ENV=$MIX_ENV PORT=4000
RUN mix local.hex --force && mix local.rebar --force
COPY mix.exs mix.lock ./
RUN mix deps.get
COPY . .
RUN mix assets.vendor && mix compile
EXPOSE 4000
CMD ["sh", "-c", "mix ecto.migrate && exec mix phx.server"]
