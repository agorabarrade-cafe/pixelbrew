FROM elixir:1.19
WORKDIR /app
ENV MIX_ENV=dev PORT=4000
RUN mix local.hex --force && mix local.rebar --force
COPY mix.exs ./
RUN mix deps.get
COPY . .
RUN mix assets.vendor && mix compile
EXPOSE 4000
CMD ["mix", "phx.server"]
