# Vercel の Node.js 26.x ランタイムと Lambda の nodejs26.x ランタイムに合わせる。
FROM node:26-trixie

ARG USERID
ARG GROUPID
ARG USERNAME

RUN apt-get update \
  && apt-get install -y --no-install-recommends git curl unzip locales \
  && rm -rf /var/lib/apt/lists/*

RUN echo "ja_JP UTF-8" > /etc/locale.gen && locale-gen

ENV LANG=ja_JP.UTF-8

# AWS CLI v2(backend の Lambda デプロイ用)。CPU アーキテクチャに合わせて取得する。
RUN curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-$(uname -m).zip" -o /tmp/awscliv2.zip \
  && unzip -q /tmp/awscliv2.zip -d /tmp \
  && /tmp/aws/install \
  && rm -rf /tmp/awscliv2.zip /tmp/aws

# GitHub CLI(公式の apt リポジトリから導入する)
RUN mkdir -p -m 755 /etc/apt/keyrings \
  && curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
    -o /etc/apt/keyrings/githubcli-archive-keyring.gpg \
  && chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg \
  && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
    > /etc/apt/sources.list.d/github-cli.list \
  && apt-get update \
  && apt-get install -y --no-install-recommends gh \
  && rm -rf /var/lib/apt/lists/*

# Vercel CLI(frontend のデプロイ用)
RUN npm install -g vercel

# ベースイメージ同梱の node ユーザー(UID/GID 1000)を削除し、
# ホストと UID/GID を揃えたユーザーを作り直す(バインドマウントの所有権のため)。
RUN (userdel -r node || true) && (groupdel node || true) \
  && groupadd -g ${GROUPID} ${USERNAME} \
  && useradd -u ${USERID} -g ${GROUPID} -s /bin/bash -m ${USERNAME}

USER ${USERID}

# 名前付きボリュームのマウント先をユーザー権限で先に作成しておく。
# 空ボリュームはイメージ側マウント先の所有権を引き継いで初期化されるため、
# これが無いと root 所有で初期化され書き込めなくなる。
RUN mkdir -p /home/${USERNAME}/.claude /home/${USERNAME}/.aws \
  /home/${USERNAME}/.local/share/com.vercel.cli /home/${USERNAME}/.config/gh

RUN curl -fsSL https://claude.ai/install.sh | bash

# Claude Code のインストール先。ログインシェル以外(docker compose exec など)でも
# claude コマンドを使えるよう、イメージの PATH に含めておく。
ENV PATH=/home/${USERNAME}/.local/bin:$PATH

WORKDIR /workspace

CMD ["/bin/bash"]
