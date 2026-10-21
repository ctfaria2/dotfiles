#!/usr/bin/env bash

# New Terminal
brew install --cask ghostty

# Install tools useful for work
brew install --cask intellij-idea

# Install SDKMAN
curl -s "https://get.sdkman.io?rcupdate=false" | zsh

source "/Users/cfaria/.sdkman/bin/sdkman-init.sh"

# Development Environment
brew install --cask docker
brew install --cask superset

# Work Chat
brew install --cask slack
brew install --cask zoom

# Work Wiki/Ticketing
brew install --cask notion

# Infrastructure
brew install aws-cdk

# GitHub tooling
brew install gh

# Install Node.js
brew install n
n install 24
brew install pnpm

# Agentic coding
brew install --cask claude-code
brew install --cask codex
brew install --cask jhlee0409/tap/claude-code-history-viewer

# JVM Tools

