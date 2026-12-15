#!/bin/bash
# Runs every time the container starts, after IRIS is up.
iris session IRIS -U SC "##class(SinceFriday.Setup).Start()"
touch /tmp/since-friday-started
